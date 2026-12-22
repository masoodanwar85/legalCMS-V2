/**
 * An invoice as a PDF, and emailing it to the client (C04.6).
 *
 * - **Sent once.** A repeat of the same request (same `Idempotency-Key`)
 *   answers with the first send. A failed send is tried again with a new key.
 * - **Kept as sent.** The PDF attached is stored with the email's row: the
 *   invoice cannot change, but the firm's details and what is paid can.
 * - **The row comes before the send**, as `sending`, and is marked after. If
 *   the server stops in between, the invoice says it is not known whether the
 *   email went, rather than showing nothing.
 * - Only an issued invoice is emailed. A draft can be looked at as a PDF,
 *   which says it is a draft.
 * - Replies go to the person who sent it, not to the server's own address.
 */
component singleton {

	property name="invoiceService"  inject="InvoiceService@billing";
	property name="settingsService" inject="InvoiceSettingsService@billing";
	property name="emails"          inject="InvoiceEmailRepository@billing";
	property name="page"            inject="InvoicePage@billing";
	property name="clock"           inject="Clock@billing";
	property name="pdfWriter"       inject="PdfWriter@documents";
	property name="documentService" inject="DocumentService@documents";
	property name="stored"          inject="StoredFileRepository@documents";
	property name="parts"           inject="MatterPartsRepository@matters";
	property name="timeline"        inject="MatterEventRepository@matters";
	property name="emailAddresses"  inject="ContactEmailRepository@clients";
	property name="postAddresses"   inject="ContactAddressRepository@clients";
	property name="reader"          inject="ValueReader@clients";
	property name="offices"         inject="OfficeRepository@core";
	property name="firms"           inject="FirmService@core";
	property name="mail"            inject="MailService@core";
	property name="log"             inject="logbox:logger:{this}";

	variables.ERROR          = "Billing.InvalidEmail";
	variables.STATE          = "Billing.InvalidState";
	variables.MAX_ADDRESSES  = 10;

	/** The invoice's PDF as it stands now: `{ bytes, name }`, or {} when it is not there or not visible. */
	struct function pdf( required numeric firmId, required struct user, required numeric id ){
		var invoice = variables.invoiceService.get( arguments.firmId, arguments.user, arguments.id );

		return invoice.isEmpty() ? {} : render( arguments.firmId, invoice );
	}

	/** What an email of this invoice would say and to whom, for the sender to check: {} when not there. */
	struct function compose( required numeric firmId, required struct user, required numeric id ){
		var invoice = variables.invoiceService.get( arguments.firmId, arguments.user, arguments.id );

		if ( invoice.isEmpty() ) {
			return {};
		}

		requireIssued( invoice );

		var firmName = nameOf( arguments.firmId, variables.settingsService.get( arguments.firmId ) );
		var billed   = billedClient( arguments.firmId, invoice );
		var found    = billed.isEmpty() ? [] : addressesOf( variables.emailAddresses, arguments.firmId, billed.contactId );
		var nl       = chr( 10 );
		var owing    = "Amount owing: #variables.page.dollars( invoice.outstanding )#, due #variables.page.dayText( invoice.dueOn )#.";

		return {
			"invoiceId"  : invoice.id,
			"to"         : found.isEmpty() ? "" : found[ 1 ].email,
			"addresses"  : found.map( ( one ) => one.email ),
			"subject"    : left( "Invoice #invoice.invoiceNumber# from #firmName#", 255 ),
			"body"       : "Dear #invoice.billToName#," & nl & nl
				& "Please find attached invoice #invoice.invoiceNumber# for #invoice.matterTitle#." & nl & nl
				& ( invoice.outstanding == "0.00" ? "Nothing is owing on this invoice." : owing ) & nl & nl
				& "Regards," & nl & arguments.user.name & nl & firmName,
			"fileName"   : fileNameOf( invoice ),
			"canSend"    : variables.mail.canSend()
		};
	}

	/**
	 * Email an issued invoice with its PDF attached.
	 *
	 * @user    { id, name, email }: replies go to the email, when there is one
	 * @sendKey The request's Idempotency-Key (required, at most 100 characters).
	 * @input   to, cc?, subject, body. Several addresses are separated by commas.
	 * @return  `{ email, repeated }`. `email.status` is `sent`, `failed`, `logged`
	 *          (development without SMTP: written to the log, not sent), or
	 *          `sending` when a first request with this key is still running.
	 */
	struct function send(
		required numeric firmId,
		required struct user,
		required numeric id,
		required string sendKey,
		required struct input
	){
		var invoice = variables.invoiceService.get( arguments.firmId, arguments.user, arguments.id );

		if ( invoice.isEmpty() ) {
			throw( type = "Billing.NotFound", message = "No such invoice." );
		}

		requireIssued( invoice );

		var key = trim( arguments.sendKey );

		if ( !len( key ) || len( key ) > 100 ) {
			throw(
				type         = variables.ERROR,
				message      = "Send an Idempotency-Key header of at most 100 characters, so a repeated request cannot email the client twice.",
				extendedInfo = "idempotencyKey"
			);
		}

		var earlier = variables.emails.findByKey( arguments.firmId, key );

		if ( !earlier.isEmpty() ) {
			return repeatOf( earlier, invoice.id );
		}

		var row = {
			"invoiceId"    : invoice.id,
			"sentTo"       : readAddresses( reader.valueOf( arguments.input, "to" ), "to", true ),
			"copiedTo"     : readAddresses( reader.valueOf( arguments.input, "cc" ), "cc", false ),
			"replyTo"      : isValid( "email", arguments.user.email ) ? arguments.user.email : "",
			"subject"      : reReplace( reader.readText( reader.valueOf( arguments.input, "subject" ), "subject", 255, variables.ERROR, true ), "[\r\n\t]+", " ", "all" ),
			"body"         : reader.readText( reader.valueOf( arguments.input, "body" ), "body", 10000, variables.ERROR, true ),
			"status"       : "sending",
			"sendKey"      : key,
			"sentByUserId" : val( arguments.user.id ),
			"sentByName"   : left( arguments.user.name, 150 )
		};

		if ( !variables.mail.canSend() ) {
			throw( type = variables.STATE, message = "Email is not set up on this server yet, so nothing was sent. Download the PDF instead, and tell whoever runs the server." );
		}

		var file = render( arguments.firmId, invoice );
		var kept = variables.documentService.storeGenerated( arguments.firmId, [
			{ "bytes" : file.bytes, "extension" : "pdf", "mimeType" : "application/pdf", "role" : "original", "name" : file.name }
		] );
		var made = {};

		row[ "fileName" ]       = file.name;
		kept[ 1 ][ "scannedAt" ] = kept[ 1 ].scanStatus == "not_scanned" ? "" : dateTimeFormat( now(), "yyyy-mm-dd HH:nn" );

		try {
			transaction {
				row[ "storedFileId" ] = variables.stored.insert( arguments.firmId, kept[ 1 ] ).id;
				made = variables.emails.insert( arguments.firmId, row );
			}
		} catch ( any e ) {
			variables.documentService.discard( arguments.firmId, kept );

			// The same request, a moment earlier, is sending it.
			var first = ( e.type ?: "" ) == "Records.AlreadyExists" ? variables.emails.findByKey( arguments.firmId, key ) : {};

			if ( !first.isEmpty() ) {
				return repeatOf( first, invoice.id );
			}

			rethrow;
		}

		var outcome = "failed";

		try {
			outcome = variables.mail.send(
				to          = made.sentTo,
				cc          = made.copiedTo,
				replyTo     = made.replyTo,
				fromName    = nameOf( arguments.firmId, variables.settingsService.get( arguments.firmId ) ),
				subject     = made.subject,
				body        = made.body,
				attachments = [ { "name" : file.name, "mimeType" : "application/pdf", "bytes" : file.bytes } ]
			);
		} catch ( any e ) {
			variables.log.error( "Invoice [#invoice.id#] of firm [#arguments.firmId#] could not be emailed: #e.message#" );
		}

		var done = variables.emails.updateInFirm( arguments.firmId, made.id, made.version, { "status" : outcome } );

		if ( outcome == "sent" ) {
			variables.timeline.add(
				arguments.firmId,
				invoice.matterId,
				"billing",
				left( "Invoice #invoice.invoiceNumber# emailed to #replace( made.sentTo, ',', ', ', 'all' )#", 255 ),
				"",
				val( arguments.user.id ),
				arguments.user.name
			);
		}

		return { "email" : variables.emails.shown( done ), "repeated" : false };
	}

	/** The PDF an email carried, ready to send: {} when it is not there or not visible. */
	struct function openSent( required numeric firmId, required struct user, required numeric emailId ){
		var sent = arguments.emailId > 0 ? variables.emails.findInFirm( arguments.firmId, arguments.emailId ) : {};

		if ( sent.isEmpty() || variables.invoiceService.get( arguments.firmId, arguments.user, sent.invoiceId ).isEmpty() || !len( sent.storedFileId ) ) {
			return {};
		}

		return variables.documentService.openStored( arguments.firmId, sent.storedFileId, sent.fileName );
	}

	/* ----------------------------------------------------------- internals */

	private struct function render( required numeric firmId, required struct invoice ){
		var details = variables.settingsService.get( arguments.firmId );
		var billed  = billedClient( arguments.firmId, arguments.invoice );
		var html    = variables.page.html(
			invoice = arguments.invoice,
			details = details,
			from    = { "name" : nameOf( arguments.firmId, details ), "lines" : officeLines( arguments.firmId ) },
			to      = {
				"name"  : len( arguments.invoice.billToName ) ? arguments.invoice.billToName : "No client",
				"lines" : billed.isEmpty() ? [] : postalLines( arguments.firmId, billed.contactId )
			},
			asOf    = variables.clock.today()
		);

		return {
			"bytes" : variables.pdfWriter.render( html ),
			"name"  : fileNameOf( arguments.invoice )
		};
	}

	private string function fileNameOf( required struct invoice ){
		return reReplace( variables.page.titleOf( arguments.invoice ), "[^A-Za-z0-9 _-]", "-", "all" ) & ".pdf";
	}

	private function requireIssued( required struct invoice ){
		if ( arguments.invoice.status != "issued" ) {
			throw( type = variables.STATE, message = "Issue the invoice before emailing it." );
		}
	}

	private struct function repeatOf( required struct earlier, required numeric invoiceId ){
		if ( arguments.earlier.invoiceId != arguments.invoiceId ) {
			throw( type = "Billing.AlreadyExists", message = "That Idempotency-Key was used to email another invoice." );
		}

		return { "email" : variables.emails.shown( arguments.earlier ), "repeated" : true };
	}

	private string function nameOf( required numeric firmId, required struct details ){
		return len( arguments.details.legalName ) ? arguments.details.legalName : variables.firms.getFirmById( arguments.firmId ).getName();
	}

	/** The matter's client the invoice bills, or {} when it bills nobody still on the matter. */
	private struct function billedClient( required numeric firmId, required struct invoice ){
		for ( var party in variables.parts.clientsFor( arguments.firmId, arguments.invoice.matterId ) ) {
			if ( party.clientId == val( arguments.invoice.billToClientId ) ) {
				return party;
			}
		}

		return {};
	}

	/** A contact's list, main one first. */
	private array function addressesOf( required any repository, required numeric firmId, required numeric contactId ){
		var found = arguments.repository.listFor( arguments.firmId, [ arguments.contactId ] );
		var key   = toString( arguments.contactId );

		return structKeyExists( found, key ) ? found[ key ] : [];
	}

	/** The postal address, else the main one. */
	private array function postalLines( required numeric firmId, required numeric contactId ){
		var all = addressesOf( variables.postAddresses, arguments.firmId, arguments.contactId );

		if ( all.isEmpty() ) {
			return [];
		}

		var postal = all.filter( ( one ) => one.kind == "postal" );
		var chosen = postal.isEmpty() ? all[ 1 ] : postal[ 1 ];
		var lines  = [ chosen.line1, chosen.line2, joined( [ chosen.suburb, chosen.state, chosen.postcode ] ) ];

		if ( chosen.country != "Australia" ) {
			lines.append( chosen.country );
		}

		return lines.filter( ( line ) => len( trim( line ) ) );
	}

	/** The first active office's address, phone and email. */
	private array function officeLines( required numeric firmId ){
		for ( var office in variables.offices.listForFirm( arguments.firmId ) ) {
			if ( office.isActive ) {
				var lines = [ office.street, joined( [ office.suburb, office.state, office.postcode ] ), office.phone, office.email ];

				return lines.filter( ( line ) => len( trim( line ) ) );
			}
		}

		return [];
	}

	private string function joined( required array parts ){
		return arguments.parts.filter( ( part ) => len( trim( part ) ) ).toList( " " );
	}

	/** "a@x.test, b@y.test" checked, as "a@x.test,b@y.test". */
	private string function readAddresses( required any given, required string field, required boolean mandatory ){
		var typed = reader.readText( arguments.given, arguments.field, 2000, variables.ERROR, arguments.mandatory );
		var found = [];

		for ( var one in listToArray( reReplace( typed, "[\s;,]+", ",", "all" ) ) ) {
			if ( len( one ) > 191 || !isValid( "email", one ) ) {
				throw( type = variables.ERROR, message = "[#left( one, 100 )#] is not an email address.", extendedInfo = arguments.field );
			}

			if ( !found.findNoCase( one ) ) {
				found.append( one );
			}
		}

		if ( arguments.mandatory && found.isEmpty() ) {
			throw( type = variables.ERROR, message = "This field is required.", extendedInfo = arguments.field );
		}

		if ( found.len() > variables.MAX_ADDRESSES ) {
			throw( type = variables.ERROR, message = "Send to #variables.MAX_ADDRESSES# addresses or fewer.", extendedInfo = arguments.field );
		}

		return found.toList();
	}

}
