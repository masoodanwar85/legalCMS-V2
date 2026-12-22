/**
 * What was said on a matter (plan module B10): emails, phone calls and file
 * notes.
 *
 * - **Seen only through the matter.** Every read and write asks
 *   `MatterAccessService` first, so a wall hides these as it hides the matter.
 * - **Never edited, never deleted.** An entry is evidence of what the client
 *   was told. One typed by hand is corrected by a new entry that names it; both
 *   stay. An imported email is what was sent, so it is not corrected at all.
 * - **Withdrawn, when it is on the wrong matter.** Its text, people and files
 *   are then hidden from everyone without `communications.withdraw`; who
 *   withdrew it, when and why stay in view. Refused under a legal hold.
 * - **The original email is kept** exactly as uploaded, beside what was read
 *   from it. An attachment of a type we do not accept is named, and stays in
 *   the original.
 * - **Recorded on a closed matter too.** A client who rings a year later is
 *   still part of the history.
 *
 * The viewer comes in as `{ id, name, zone, readsWithdrawn }`: `zone` is the
 * firm's timezone, which typed times are in and shown times go out in.
 */
component singleton {

	property name="communications"  inject="CommunicationRepository@communications";
	property name="participants"    inject="CommunicationParticipantRepository@communications";
	property name="files"           inject="CommunicationFileRepository@communications";
	property name="emlReader"       inject="EmlReader@communications";
	property name="msgReader"       inject="MsgReader@communications";
	property name="documentService" inject="DocumentService@documents";
	property name="stored"          inject="StoredFileRepository@documents";
	property name="store"           inject="FileStore@documents";
	property name="policy"          inject="UploadPolicy@documents";
	property name="scanner"         inject="FileScanner@documents";
	property name="matters"         inject="MatterRepository@matters";
	property name="parts"           inject="MatterPartsRepository@matters";
	property name="walls"           inject="MatterAccessService@matters";
	property name="holds"           inject="LegalHoldService@matters";
	property name="timeline"        inject="MatterEventRepository@matters";
	property name="reader"          inject="ValueReader@clients";

	variables.ERROR         = "Communications.InvalidCommunication";
	variables.KINDS         = [ "email", "call", "file_note" ];
	variables.WAYS          = [ "incoming", "outgoing" ];
	variables.KIND_NAMES    = { "email" : "Email", "call" : "Phone call", "file_note" : "File note" };
	variables.KIND_ROLES    = { "email" : [ "from", "to", "cc", "bcc" ], "call" : [ "spoke_with" ], "file_note" : [ "present" ] };
	variables.MAX_PEOPLE    = 500;
	variables.MAX_BODY      = 1000000;
	variables.EXCERPT_CHARS = 280;

	/* ============================================================== reads */

	/** @filters { kind?, q? } */
	numeric function count( required numeric firmId, required struct viewer, required numeric matterId, struct filters = {} ){
		variables.walls.requireVisible( arguments.firmId, arguments.viewer, arguments.matterId );

		return variables.communications.countFor( arguments.firmId, arguments.matterId, readFilters( arguments.viewer, arguments.filters ) );
	}

	/** A page of a matter's entries, newest first, each with an excerpt instead of its text. */
	array function list(
		required numeric firmId,
		required struct viewer,
		required numeric matterId,
		struct filters = {},
		numeric limit  = 25,
		numeric offset = 0
	){
		variables.walls.requireVisible( arguments.firmId, arguments.viewer, arguments.matterId );

		var found = [];

		for ( var record in variables.communications.page(
			arguments.firmId,
			arguments.matterId,
			readFilters( arguments.viewer, arguments.filters ),
			arguments.limit,
			arguments.offset
		) ) {
			var shown = show( arguments.firmId, arguments.viewer, record );

			shown[ "excerpt" ] = left( reReplace( left( shown.body, 2000 ), "\s+", " ", "all" ), variables.EXCERPT_CHARS );
			structDelete( shown, "body" );
			found.append( shown );
		}

		return found;
	}

	/** One entry with its full text, or {} when not there or not visible. */
	struct function get( required numeric firmId, required struct viewer, required numeric id ){
		var record = arguments.id > 0 ? variables.communications.findInFirm( arguments.firmId, arguments.id ) : {};

		if ( record.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.viewer, record.matterId ) ) {
			return {};
		}

		return show( arguments.firmId, arguments.viewer, record );
	}

	/* ============================================================= writes */

	/**
	 * An email, call or file note typed by hand, or a correction of one.
	 *
	 * @input matterId, kind, occurredAt (the firm's local time), subject, body,
	 *        direction (not for a file note), durationMinutes?, participants?
	 *        [ { role, name?, address?, contactId? } ], correctsId?
	 */
	struct function record( required numeric firmId, required struct viewer, required struct input ){
		var given    = arguments.input;
		var matterId = readRequiredId( given, "matterId" );

		variables.walls.requireVisible( arguments.firmId, arguments.viewer, matterId );

		var correctsId = reader.readId( reader.valueOf( given, "correctsId" ), "correctsId", variables.ERROR );
		var kind       = reader.readChoice( reader.valueOf( given, "kind" ), variables.KINDS, "kind", variables.ERROR );
		var data       = {
			"matterId"                : matterId,
			"kind"                    : kind,
			"source"                  : "typed",
			"direction"               : kind == "file_note" ? "" : reader.readChoice( reader.valueOf( given, "direction" ), variables.WAYS, "direction", variables.ERROR ),
			"occurredAt"              : readMoment( reader.valueOf( given, "occurredAt" ), arguments.viewer.zone ),
			"subject"                 : reader.readText( reader.valueOf( given, "subject" ), "subject", 500, variables.ERROR, true ),
			"body"                    : reader.readText( reader.valueOf( given, "body" ), "body", 100000, variables.ERROR, true ),
			"durationMinutes"         : readDuration( reader.valueOf( given, "durationMinutes" ) ),
			"correctsCommunicationId" : correctsId,
			"recordedByUserId"        : val( arguments.viewer.id ),
			"recordedByName"          : left( arguments.viewer.name, 150 )
		};
		var people = readPeople( arguments.firmId, matterId, kind, reader.valueOf( given, "participants", [] ) );
		var made   = {};

		transaction {
			// So two corrections of one entry cannot both be let through.
			variables.matters.lockRow( arguments.firmId, matterId );

			if ( correctsId > 0 ) {
				requireCorrectable( arguments.firmId, matterId, kind, correctsId );
			}

			made = variables.communications.insert( arguments.firmId, data );
			addPeople( arguments.firmId, made.id, people );
			note( arguments.firmId, arguments.viewer, matterId, variables.KIND_NAMES[ kind ] & ( correctsId > 0 ? " corrected" : " recorded" ) );
		}

		return get( arguments.firmId, arguments.viewer, made.id );
	}

	/**
	 * Save an email from its file (.eml or Outlook's .msg), with its attachments.
	 *
	 * @input  matterId, direction? (worked out from the sender when not given)
	 * @upload { path, clientFile }: the staged upload
	 * @throws Communications.InvalidEmail, Communications.EmailExists, Documents.UnusableFile
	 */
	struct function importEmail( required numeric firmId, required struct viewer, required struct input, required struct upload ){
		var matterId = readRequiredId( arguments.input, "matterId" );

		variables.walls.requireVisible( arguments.firmId, arguments.viewer, matterId );

		var direction = reader.valueOf( arguments.input, "direction" );

		if ( !isSimpleValue( direction ) || len( trim( direction ) ) ) {
			direction = reader.readChoice( direction, variables.WAYS, "direction", variables.ERROR );
		}

		var size = getFileInfo( arguments.upload.path ).size;

		if ( size > variables.policy.maxBytes() ) {
			throw(
				type         = "Communications.InvalidEmail",
				message      = "That email is larger than the #numberFormat( variables.policy.maxBytes() / 1048576, '9' )# MB limit.",
				extendedInfo = "file"
			);
		}

		var bytes     = fileReadBinary( arguments.upload.path );
		var isOutlook = variables.msgReader.looksLike( bytes );
		var email     = isOutlook ? variables.msgReader.read( bytes ) : variables.emlReader.read( bytes );

		// Without a real date it was never sent, or is not an email we can place.
		if ( val( left( email.sentAt, 4 ) ) < 1970 ) {
			throw(
				type         = "Communications.InvalidEmail",
				message      = "That email has no sent date, so it may be a draft. If it was sent, record it by typing it in.",
				extendedInfo = "file"
			);
		}

		if ( email.people.len() > variables.MAX_PEOPLE ) {
			throw( type = "Communications.InvalidEmail", message = "That email has more than #variables.MAX_PEOPLE# people on it.", extendedInfo = "file" );
		}

		var key = variables.store.hashBytes(
			len( email.messageId ) ? charsetDecode( "id:" & lCase( email.messageId ), "utf-8" ) : bytes
		);

		refuseIfSaved( arguments.firmId, matterId, key );

		var sender = email.people.filter( ( one ) => one.role == "from" );

		if ( !len( direction ) ) {
			direction = sender.len() && variables.communications.isFirmAddress( arguments.firmId, sender[ 1 ].address ) ? "outgoing" : "incoming";
		}

		var kept = keepAll( arguments.firmId, arguments.upload, email, isOutlook );
		var made = {};

		try {
			transaction {
				variables.matters.lockRow( arguments.firmId, matterId );
				refuseIfSaved( arguments.firmId, matterId, key );

				made = variables.communications.insert( arguments.firmId, {
					"matterId"         : matterId,
					"kind"             : "email",
					"source"           : "imported",
					"direction"        : direction,
					"occurredAt"       : email.sentAt,
					"subject"          : len( email.subject ) ? left( email.subject, 500 ) : "(no subject)",
					"body"             : fitted( email.body ),
					"messageId"        : left( email.messageId, 500 ),
					"messageKey"       : key,
					"recordedByUserId" : val( arguments.viewer.id ),
					"recordedByName"   : left( arguments.viewer.name, 150 )
				} );
				addPeople( arguments.firmId, made.id, withContacts( arguments.firmId, matterId, email.people ) );
				addFiles( arguments.firmId, arguments.viewer, made.id, kept );
				note( arguments.firmId, arguments.viewer, matterId, direction == "incoming" ? "Email received, saved" : "Email sent, saved" );
			}
		} catch ( any e ) {
			discard( arguments.firmId, kept );
			rethrow;
		}

		return get( arguments.firmId, arguments.viewer, made.id );
	}

	/** Add a file to an entry: a scan of handwritten notes, a letter discussed on a call. */
	struct function attach( required numeric firmId, required struct viewer, required numeric id, required struct upload ){
		var record    = requireStanding( arguments.firmId, arguments.viewer, arguments.id );
		var extension = variables.policy.check( arguments.upload.path, arguments.upload.clientFile );
		var kept      = [ keep(
			arguments.firmId,
			arguments.upload.path,
			variables.policy.cleanName( arguments.upload.clientFile ),
			extension,
			variables.policy.mimeOf( extension ),
			"added"
		) ];

		try {
			transaction {
				variables.matters.lockRow( arguments.firmId, record.matterId );
				requireStanding( arguments.firmId, arguments.viewer, record.id );
				addFiles( arguments.firmId, arguments.viewer, record.id, kept );
				note( arguments.firmId, arguments.viewer, record.matterId, "File added to #lCase( variables.KIND_NAMES[ record.kind ] )#" );
			}
		} catch ( any e ) {
			discard( arguments.firmId, kept );
			rethrow;
		}

		return get( arguments.firmId, arguments.viewer, record.id );
	}

	/**
	 * Take an entry off the record without deleting it. Whoever recorded it may;
	 * anyone else needs `communications.withdraw`.
	 *
	 * @input reason
	 */
	struct function withdraw( required numeric firmId, required struct viewer, required numeric id, required struct input ){
		var record = requireStanding( arguments.firmId, arguments.viewer, arguments.id );
		var reason = reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 1000, variables.ERROR, true );

		if ( !arguments.viewer.readsWithdrawn && val( record.recordedByUserId ) != val( arguments.viewer.id ) ) {
			throw( type = "Communications.WithdrawForbidden", message = "Only the person who recorded this, or someone who may withdraw any entry, can withdraw it." );
		}

		transaction {
			// Locks the matter too, so an entry cannot be withdrawn as a hold goes on.
			variables.holds.requireNotHeld( arguments.firmId, [ record.matterId ] );
			variables.communications.updateInFirm( arguments.firmId, record.id, record.version, {
				"withdrawnAt"       : now(),
				"withdrawnByUserId" : val( arguments.viewer.id ),
				"withdrawnByName"   : left( arguments.viewer.name, 150 ),
				"withdrawnReason"   : reason,
				// So the same email can be saved here again.
				"messageKey"        : ""
			} );
			note( arguments.firmId, arguments.viewer, record.matterId, "#variables.KIND_NAMES[ record.kind ]# withdrawn from the record" );
		}

		return get( arguments.firmId, arguments.viewer, record.id );
	}

	/* ============================================================== files */

	/** @return { path, name, mimeType }, or {} when not there or not visible */
	struct function openFile( required numeric firmId, required struct viewer, required numeric fileId ){
		var file = readableFile( arguments.firmId, arguments.viewer, arguments.fileId );

		return file.isEmpty() ? {} : variables.documentService.openStored( arguments.firmId, file.storedFileId, file.originalName );
	}

	/**
	 * Make an attachment a document of the matter, with its own versions and
	 * approval. The entry keeps its copy. The document is a record of its own
	 * from then on: withdrawing the entry does not take it away.
	 *
	 * @input title?, kind?, category?
	 * @return { document, entryBefore, entryAfter }
	 */
	struct function saveAsDocument( required numeric firmId, required struct viewer, required numeric fileId, required struct input ){
		var file = readableFile( arguments.firmId, arguments.viewer, arguments.fileId );

		if ( file.isEmpty() ) {
			throw( type = "Communications.NotFound", message = "No such file." );
		}

		if ( file.role == "original" ) {
			throw( type = variables.ERROR, message = "The original email stays with its entry. Save its attachments instead." );
		}

		if ( len( file.documentId ) ) {
			throw( type = "Communications.DocumentExists", message = "That file is already saved as a document." );
		}

		var details = {
			"title"    : reader.readText( reader.valueOf( arguments.input, "title" ), "title", 255, variables.ERROR ),
			"kind"     : reader.readText( reader.valueOf( arguments.input, "kind" ), "kind", 40, variables.ERROR ),
			"category" : reader.valueOf( arguments.input, "category" ),
			"note"     : "From an entry in the communications record"
		};

		if ( !len( details.title ) ) {
			details.title = left( reReplace( file.originalName, "\.[^.]+$", "" ), 255 );
		}

		if ( !len( details.kind ) ) {
			details.kind = "correspondence";
		}

		var record   = variables.communications.findInFirm( arguments.firmId, file.communicationId );
		var before   = get( arguments.firmId, arguments.viewer, record.id );
		var document = {};

		transaction {
			// Not from an entry withdrawn a moment ago, nor by someone who may still read one.
			variables.matters.lockRow( arguments.firmId, record.matterId );
			requireStanding( arguments.firmId, arguments.viewer, record.id );
			document = variables.documentService.createFromStored(
				arguments.firmId,
				arguments.viewer,
				record.matterId,
				details,
				file.storedFileId,
				file.originalName
			);
			// The version check refuses a second save made at the same moment, and rolls its document back.
			variables.files.updateInFirm( arguments.firmId, file.id, file.version, { "documentId" : document.id } );
		}

		return { "document" : document, "entryBefore" : before, "entryAfter" : get( arguments.firmId, arguments.viewer, record.id ) };
	}

	/* ========================================================== internals */

	/** An entry as the API gives it, hiding what a withdrawn one said from those who may not read it. */
	private struct function show( required numeric firmId, required struct viewer, required struct record ){
		var shown  = duplicate( arguments.record );
		var hidden = len( shown.withdrawnAt ) > 0 && !arguments.viewer.readsWithdrawn;

		structDelete( shown, "messageKey" );
		structDelete( shown, "messageId" );

		shown[ "occurredLocal" ] = localTime( shown.occurredAt, arguments.viewer.zone );
		shown[ "correctedById" ] = variables.communications.correctedBy( arguments.firmId, shown.id );
		shown[ "canWithdraw" ]   = len( shown.withdrawnAt ) == 0
			&& ( arguments.viewer.readsWithdrawn || val( shown.recordedByUserId ) == val( arguments.viewer.id ) );
		shown[ "isHidden" ]      = hidden;

		if ( hidden ) {
			shown.subject           = "";
			shown.body              = "";
			shown.durationMinutes   = "";
			shown[ "participants" ] = [];
			shown[ "files" ]        = [];

			return shown;
		}

		shown[ "participants" ] = [];

		for ( var one in variables.participants.forCommunication( arguments.firmId, shown.id ) ) {
			shown.participants.append( { "role" : one.role, "name" : one.name, "address" : one.address, "contactId" : one.contactId } );
		}

		shown[ "files" ] = [];

		for ( var link in variables.files.forCommunication( arguments.firmId, shown.id ) ) {
			var held = len( link.storedFileId ) ? variables.stored.findInFirm( arguments.firmId, link.storedFileId ) : {};

			shown.files.append( {
				"id"            : link.id,
				"role"          : link.role,
				"originalName"  : link.originalName,
				"isKept"        : !held.isEmpty(),
				"notKeptReason" : link.notKeptReason,
				"sizeBytes"     : held.isEmpty() ? 0 : held.sizeBytes,
				"extension"     : held.isEmpty() ? "" : held.extension,
				"scanStatus"    : held.isEmpty() ? "" : held.scanStatus,
				"documentId"    : link.documentId,
				"addedByName"   : link.addedByName
			} );
		}

		return shown;
	}

	private struct function readFilters( required struct viewer, required struct filters ){
		var kind = reader.valueOf( arguments.filters, "kind" );

		return {
			"kind"           : isSimpleValue( kind ) && len( trim( kind ) ) ? reader.readChoice( kind, variables.KINDS, "kind", variables.ERROR ) : "",
			"words"          : reader.readText( reader.valueOf( arguments.filters, "q" ), "q", 200, variables.ERROR ),
			"readsWithdrawn" : arguments.viewer.readsWithdrawn
		};
	}

	/** A file link the viewer may use: its matter visible, its entry not hidden from them, its bytes kept. */
	private struct function readableFile( required numeric firmId, required struct viewer, required numeric fileId ){
		var link   = arguments.fileId > 0 ? variables.files.findInFirm( arguments.firmId, arguments.fileId ) : {};
		var record = link.isEmpty() ? {} : get( arguments.firmId, arguments.viewer, link.communicationId );

		return record.isEmpty() || record.isHidden || !len( link.storedFileId ) ? {} : link;
	}

	/** @throws Communications.NotFound, or InvalidCommunication when it is already withdrawn */
	private struct function requireStanding( required numeric firmId, required struct viewer, required numeric id ){
		var record = arguments.id > 0 ? variables.communications.findInFirm( arguments.firmId, arguments.id ) : {};

		if ( record.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.viewer, record.matterId ) ) {
			throw( type = "Communications.NotFound", message = "No such entry." );
		}

		if ( len( record.withdrawnAt ) ) {
			throw( type = variables.ERROR, message = "That entry has been withdrawn." );
		}

		return record;
	}

	private function requireCorrectable( required numeric firmId, required numeric matterId, required string kind, required numeric correctsId ){
		var old = variables.communications.findInFirm( arguments.firmId, arguments.correctsId );

		// The same matter only, so this cannot be used to learn of another's entries.
		if ( old.isEmpty() || old.matterId != arguments.matterId || old.kind != arguments.kind || len( old.withdrawnAt ) ) {
			throw( type = variables.ERROR, message = "Choose an entry of this matter to correct.", extendedInfo = "correctsId" );
		}

		if ( old.source == "imported" ) {
			throw( type = variables.ERROR, message = "A saved email is what was sent, so it cannot be corrected. Withdraw it if it is on the wrong matter.", extendedInfo = "correctsId" );
		}

		if ( variables.communications.correctedBy( arguments.firmId, old.id ) > 0 ) {
			throw( type = variables.ERROR, message = "That entry has already been corrected. Correct the newer one.", extendedInfo = "correctsId" );
		}
	}

	private function refuseIfSaved( required numeric firmId, required numeric matterId, required string messageKey ){
		if ( variables.communications.idOfMessage( arguments.firmId, arguments.matterId, arguments.messageKey ) > 0 ) {
			throw( type = "Communications.EmailExists", message = "That email is already saved on this matter.", extendedInfo = "file" );
		}
	}

	/* ---------------------------------------------------- reading what was typed */

	private numeric function readRequiredId( required struct input, required string field ){
		var id = reader.readId( reader.valueOf( arguments.input, arguments.field ), arguments.field, variables.ERROR );

		if ( id == 0 ) {
			throw( type = variables.ERROR, message = "This field is required.", extendedInfo = arguments.field );
		}

		return id;
	}

	/** A time in the firm's own zone, as UTC. Not in the future: this records what happened. */
	private string function readMoment( required any given, required string zone ){
		var typed   = reader.readDateTime( arguments.given, "occurredAt", variables.ERROR, true );
		var instant = createObject( "java", "java.time.LocalDateTime" )
			.parse( replace( typed, " ", "T" ) )
			.atZone( createObject( "java", "java.time.ZoneId" ).of( arguments.zone ) )
			.toInstant();

		// A few minutes' grace, for a clock on someone's desk that runs fast.
		if ( instant.toEpochMilli() > now().getTime() + 300000 ) {
			throw( type = variables.ERROR, message = "Cannot be in the future.", extendedInfo = "occurredAt" );
		}

		return left( replace( instant.toString(), "T", " " ), 19 );
	}

	/** A stored UTC time as `yyyy-mm-dd HH:nn` on the firm's own clock. */
	private string function localTime( required string iso, required string zone ){
		return replace(
			left(
				createObject( "java", "java.time.OffsetDateTime" )
					.parse( javacast( "string", arguments.iso ) )
					.atZoneSameInstant( createObject( "java", "java.time.ZoneId" ).of( arguments.zone ) )
					.toLocalDateTime()
					.toString(),
				16
			),
			"T",
			" "
		);
	}

	private any function readDuration( required any given ){
		if ( !isSimpleValue( arguments.given ) || ( len( trim( arguments.given ) ) && !reFind( "^[0-9]{1,4}$", trim( arguments.given ) ) ) ) {
			throw( type = variables.ERROR, message = "Must be a whole number of minutes.", extendedInfo = "durationMinutes" );
		}

		return trim( arguments.given );
	}

	private array function readPeople( required numeric firmId, required numeric matterId, required string kind, required any given ){
		if ( !isArray( arguments.given ) || arguments.given.len() > variables.MAX_PEOPLE ) {
			throw( type = variables.ERROR, message = "Must be a list of people.", extendedInfo = "participants" );
		}

		var names  = {};
		var people = [];

		for ( var client in variables.parts.clientsFor( arguments.firmId, arguments.matterId ) ) {
			names[ client.contactId ] = client.name;
		}

		for ( var other in variables.parts.participantsFor( arguments.firmId, arguments.matterId ) ) {
			names[ other.contactId ] = other.name;
		}

		for ( var one in arguments.given ) {
			if ( !isStruct( one ) ) {
				throw( type = variables.ERROR, message = "Must be a list of people.", extendedInfo = "participants" );
			}

			var contactId = reader.readId( reader.valueOf( one, "contactId" ), "participants", variables.ERROR );
			var name      = reader.readText( reader.valueOf( one, "name" ), "participants", 255, variables.ERROR );
			var address   = reader.readText( reader.valueOf( one, "address" ), "participants", 255, variables.ERROR );

			if ( contactId > 0 && !structKeyExists( names, contactId ) ) {
				throw( type = variables.ERROR, message = "Choose someone on this matter, or type their name.", extendedInfo = "participants" );
			}

			if ( contactId > 0 && !len( name ) ) {
				name = left( names[ contactId ], 255 );
			}

			// An empty row left on the form.
			if ( !len( name ) && !len( address ) ) {
				continue;
			}

			people.append( {
				"role"      : reader.readChoice( reader.valueOf( one, "role" ), variables.KIND_ROLES[ arguments.kind ], "participants", variables.ERROR ),
				"name"      : name,
				"address"   : address,
				"contactId" : contactId
			} );
		}

		// Who it was with is the point of an email or a call. A note may be the writer's alone.
		for ( var needed in ( arguments.kind == "email" ? [ "from", "to" ] : ( arguments.kind == "call" ? [ "spoke_with" ] : [] ) ) ) {
			if ( !people.some( ( one ) => one.role == needed ) ) {
				throw(
					type         = variables.ERROR,
					message      = arguments.kind == "call" ? "Say who the call was with." : "Say who the email was from and to.",
					extendedInfo = "participants"
				);
			}
		}

		return people;
	}

	/* ------------------------------------------------------- keeping an email */

	/** Match an email's addresses to the matter's own people, and to nobody else's. */
	private array function withContacts( required numeric firmId, required numeric matterId, required array people ){
		var known   = variables.communications.contactsByAddress( arguments.firmId, arguments.matterId );
		var matched = [];

		for ( var one in arguments.people ) {
			matched.append( {
				"role"      : one.role,
				"name"      : one.name,
				"address"   : one.address,
				"contactId" : len( one.address ) && structKeyExists( known, one.address ) ? known[ one.address ] : 0
			} );
		}

		return matched;
	}

	/** Text cut to what is worth holding twice; the original file has all of it. */
	private string function fitted( required string body ){
		return len( arguments.body ) <= variables.MAX_BODY
			? arguments.body
			: left( arguments.body, variables.MAX_BODY ) & chr( 10 ) & chr( 10 ) & "[This email is very long. The rest is in the original.]";
	}

	/**
	 * Scan and store the email and its attachments, before any transaction is
	 * open. If one fails the scan nothing is kept.
	 *
	 * @return the original first; one not kept has `notKeptReason` and no storage key
	 */
	private array function keepAll( required numeric firmId, required struct upload, required struct email, required boolean isOutlook ){
		var kept   = [];
		var folder = variables.store.newStagingDirectory();

		try {
			for ( var file in arguments.email.attachments ) {
				var name   = variables.policy.cleanName( file.name );
				var reason = file.isInline ? "A picture shown inside the message" : ( file.isMessage ? "Another email, attached to this one" : ( file.isUnclear ? "Sent in a form that cannot be copied out exactly" : "" ) );
				var staged = folder & "/upload";

				if ( !len( reason ) ) {
					fileWrite( staged, file.bytes );

					try {
						var extension = variables.policy.check( staged, name );
					} catch ( "Documents.InvalidFile" e ) {
						reason = left( listFirst( e.message, "." ), 200 );
					}
				}

				kept.append(
					len( reason )
						? { "role" : "attachment", "originalName" : name, "notKeptReason" : reason }
						: keep( arguments.firmId, staged, name, extension, variables.policy.mimeOf( extension ), "attachment" )
				);
			}

			var ending = arguments.isOutlook ? "msg" : "eml";
			var title  = variables.policy.cleanName( arguments.upload.clientFile );

			kept.prepend( keep(
				arguments.firmId,
				arguments.upload.path,
				lCase( listLast( title, "." ) ) == ending ? title : left( title, 250 ) & "." & ending,
				ending,
				arguments.isOutlook ? "application/vnd.ms-outlook" : "message/rfc822",
				"original"
			) );
		} catch ( any e ) {
			discard( arguments.firmId, kept );
			rethrow;
		} finally {
			variables.store.removeStaging( folder );
		}

		return kept;
	}

	/** Scan one staged file and move it into storage. */
	private struct function keep(
		required numeric firmId,
		required string path,
		required string name,
		required string extension,
		required string mimeType,
		required string role
	){
		var scan = variables.scanner.scan( arguments.path );

		if ( scan.status == "infected" ) {
			throw( type = "Documents.UnusableFile", message = "[#arguments.name#] failed the malware scan, so nothing was saved.", extendedInfo = "file" );
		}

		var put = variables.store.put( arguments.firmId, arguments.path, arguments.extension );

		put[ "extension" ]    = arguments.extension;
		put[ "mimeType" ]     = arguments.mimeType;
		put[ "role" ]         = arguments.role;
		put[ "originalName" ] = arguments.name;
		put[ "scanStatus" ]   = scan.status;
		put[ "scanDetail" ]   = scan.detail;
		put[ "scannedAt" ]    = scan.status == "not_scanned" ? "" : dateTimeFormat( now(), "yyyy-mm-dd HH:nn" );

		return put;
	}

	private function discard( required numeric firmId, required array kept ){
		for ( var one in arguments.kept ) {
			if ( structKeyExists( one, "storageKey" ) ) {
				variables.store.remove( arguments.firmId, one.storageKey );
			}
		}
	}

	private function addPeople( required numeric firmId, required numeric communicationId, required array people ){
		for ( var one in arguments.people ) {
			var row = duplicate( one );

			row[ "communicationId" ] = arguments.communicationId;
			variables.participants.insert( arguments.firmId, row );
		}
	}

	private function addFiles( required numeric firmId, required struct viewer, required numeric communicationId, required array kept ){
		for ( var one in arguments.kept ) {
			var isKept = structKeyExists( one, "storageKey" );

			variables.files.insert( arguments.firmId, {
				"communicationId" : arguments.communicationId,
				"storedFileId"    : isKept ? variables.stored.insert( arguments.firmId, one ).id : 0,
				"role"            : one.role,
				"originalName"    : one.originalName,
				"notKeptReason"   : isKept ? "" : one.notKeptReason,
				"addedByUserId"   : val( arguments.viewer.id ),
				"addedByName"     : left( arguments.viewer.name, 150 )
			} );
		}
	}

	/**
	 * The timeline says that something was recorded, never its subject or who
	 * it was with: timeline entries stay when one on the wrong matter is withdrawn.
	 */
	private function note( required numeric firmId, required struct viewer, required numeric matterId, required string summary ){
		variables.timeline.add( arguments.firmId, arguments.matterId, "communication", arguments.summary, "", val( arguments.viewer.id ), arguments.viewer.name );
	}

}
