/**
 * Wills and codicils (plan E01): one client's instructions, approved, signed
 * and in the end retired.
 *
 *     draft ──approve──> approved ──sign──> signed ──retire──> retired
 *       ^                   │          (any of them can be retired, with a reason)
 *       └─────redraft───────┘
 *
 * - **One person, one will.** Two spouses on a matter are two wills.
 * - **Saved whole.** The people, gifts and shares are sent with the will, so
 *   one version covers them all and two people cannot each save half.
 * - **Approved text never changes.** Only a draft can be edited. To change an
 *   approved one, take it back to draft, which drops the approval.
 * - **What approval checks is arithmetic and gaps, not law.** The shares must
 *   make exactly one whole, and a condition must say what happens if it is
 *   not met. Anything else worth a look must be explained in a note. Whether
 *   a will is valid, or properly signed, is for the lawyer.
 * - **Signing one will does not retire another.** Whether it revokes an
 *   earlier will is a legal question, so a person says so.
 */
component singleton {

	property name="wills"        inject="WillRepository@estates";
	property name="appointments" inject="WillAppointmentRepository@estates";
	property name="gifts"        inject="WillGiftRepository@estates";
	property name="residue"      inject="WillResidueRepository@estates";
	property name="input"        inject="EstateInput@estates";
	property name="parts"        inject="MatterPartsRepository@matters";
	property name="walls"        inject="MatterAccessService@matters";
	property name="timeline"     inject="MatterEventRepository@matters";
	property name="clock"        inject="MatterClock@matters";
	property name="reader"       inject="ValueReader@clients";
	property name="money"        inject="Money@billing";
	property name="mergeFields"  inject="WillMergeFields@estates";
	property name="templates"    inject="TemplateService@documents";
	property name="documents"    inject="DocumentService@documents";
	property name="versions"     inject="DocumentVersionRepository@documents";
	property name="holds"        inject="LegalHoldService@matters";

	variables.ERROR      = "Estates.InvalidWill";
	variables.KINDS      = [ "will", "codicil" ];
	variables.STATUSES   = [ "draft", "approved", "signed", "retired" ];
	variables.ROLES      = [ "executor", "substitute_executor", "trustee", "guardian", "substitute_guardian", "other" ];
	variables.GIFT_KINDS = [ "money", "property", "item", "other" ];
	variables.MAX_ROWS   = 100;
	variables.WISHES     = [
		{ name : "background", max : 20000 },
		{ name : "funeralWishes", max : 5000 },
		{ name : "otherWishes", max : 20000 }
	];

	/* ---------------------------------------------------------------- reads */

	numeric function count( required numeric firmId, required struct user, required struct input ){
		return variables.wills.countSearch( arguments.firmId, val( arguments.user.id ), variables.input.filters( arguments.input, variables.STATUSES, variables.ERROR ) );
	}

	/** @input q, status, matterId */
	array function list( required numeric firmId, required struct user, required struct input, numeric limit = 25, numeric offset = 0 ){
		return variables.wills.search(
			arguments.firmId,
			val( arguments.user.id ),
			variables.input.filters( arguments.input, variables.STATUSES, variables.ERROR ),
			arguments.limit,
			arguments.offset
		);
	}

	/**
	 * The will with its people, gifts, shares, and `issues`: what stands in
	 * the way of approving a draft, or has to be explained.
	 *
	 * @return {} when there is none or its matter is hidden from the user
	 */
	struct function get( required numeric firmId, required struct user, required numeric id ){
		var record = arguments.id > 0 ? variables.wills.findInFirm( arguments.firmId, arguments.id ) : {};

		if ( record.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, record.matterId ) ) {
			return {};
		}

		var only = { "will_id" : record.id };

		record[ "appointments" ] = variables.appointments.listForFirm( arguments.firmId, 0, 0, only );
		record[ "gifts" ]        = variables.gifts.listForFirm( arguments.firmId, 0, 0, only );
		record[ "residue" ]      = variables.residue.listForFirm( arguments.firmId, 0, 0, only );
		record[ "issues" ]       = record.status == "draft" ? issuesOf( record ) : [];
		record[ "signedDocument" ] = {};

		var signedCopy = record.signedDocumentVersionId > 0 ? variables.versions.findInFirm( arguments.firmId, record.signedDocumentVersionId ) : {};

		if ( !signedCopy.isEmpty() ) {
			var holder = variables.documents.get( arguments.firmId, arguments.user, signedCopy.documentId );

			record[ "signedDocument" ] = {
				"documentId"    : signedCopy.documentId,
				"versionNumber" : signedCopy.versionNumber,
				"title"         : holder.isEmpty() ? "" : holder.title
			};
		}

		return record;
	}

	/* --------------------------------------------------------------- writes */

	/** @input matterId, clientId, kind?, testatorName?, background?, funeralWishes?, otherWishes?, appointments?, gifts?, residue? */
	struct function create( required numeric firmId, required struct user, required struct input ){
		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );
		var clientId = reader.readId( reader.valueOf( arguments.input, "clientId" ), "clientId", variables.ERROR );

		variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );

		var person = variables.parts.clientsFor( arguments.firmId, matterId ).filter( ( c ) => c.clientId == clientId );

		if ( person.isEmpty() || person[ 1 ].kind != "individual" ) {
			invalid( "clientId", "Choose a person who is a client of this matter." );
		}

		var data = variables.input.fields( arguments.input, variables.WISHES, variables.ERROR );
		var rows = readRows( arguments.firmId, arguments.input );
		var name = reader.readText( reader.valueOf( arguments.input, "testatorName" ), "testatorName", 255, variables.ERROR );
		var made = {};

		structAppend( data, {
			"matterId"        : matterId,
			"clientId"        : clientId,
			"testatorName"    : len( name ) ? name : left( person[ 1 ].name, 255 ),
			"kind"            : reader.readChoice( reader.valueOf( arguments.input, "kind", "will" ), variables.KINDS, "kind", variables.ERROR ),
			"status"          : "draft",
			"createdByUserId" : val( arguments.user.id ),
			"createdByName"   : left( arguments.user.name, 150 )
		} );

		transaction {
			variables.walls.requireOpen( arguments.firmId, matterId, variables.ERROR, "prepare a will" );
			made = variables.wills.insert( arguments.firmId, data );
			saveRows( arguments.firmId, made.id, rows );
			note( arguments.firmId, arguments.user, made, "drafted" );
		}

		return get( arguments.firmId, arguments.user, made.id );
	}

	/** Change a draft. A list that is sent replaces the whole list. @input as create(), without matterId and clientId */
	struct function update(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = requireWill( arguments.firmId, arguments.user, arguments.id );
		var data    = variables.input.fields( arguments.input, variables.WISHES, variables.ERROR, false );
		var rows    = readRows( arguments.firmId, arguments.input );

		if ( structKeyExists( arguments.input, "testatorName" ) ) {
			data[ "testatorName" ] = reader.readText( reader.valueOf( arguments.input, "testatorName" ), "testatorName", 255, variables.ERROR, true );
		}

		transaction {
			variables.walls.requireOpen( arguments.firmId, current.matterId, variables.ERROR, "change this will" );
			requireStatus( arguments.firmId, current.id, [ "draft" ], "Only a draft can be changed. Take this one back to draft first." );
			variables.wills.updateInFirm( arguments.firmId, current.id, arguments.version, data );
			saveRows( arguments.firmId, current.id, rows );
		}

		return get( arguments.firmId, arguments.user, current.id );
	}

	/** @input note (needed when something is worth explaining) */
	struct function approve(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = requireWill( arguments.firmId, arguments.user, arguments.id );
		var why     = reader.readText( reader.valueOf( arguments.input, "note" ), "note", 1000, variables.ERROR );

		transaction {
			variables.walls.requireOpen( arguments.firmId, current.matterId, variables.ERROR, "approve this will" );
			requireStatus( arguments.firmId, current.id, [ "draft" ], "Only a draft can be approved." );
			// First, so that what is checked below is the version the approver read.
			variables.wills.updateInFirm( arguments.firmId, current.id, arguments.version, {
				"status"           : "approved",
				"approvedAt"       : now(),
				"approvedByUserId" : val( arguments.user.id ),
				"approvedByName"   : left( arguments.user.name, 150 ),
				"approvalNote"     : why
			} );

			for ( var issue in issuesOf( get( arguments.firmId, arguments.user, current.id ) ) ) {
				if ( issue.blocking ) {
					invalid( "status", issue.message );
				}

				if ( !len( why ) ) {
					invalid( "note", "Say why this is all right: #issue.message#" );
				}
			}

			note( arguments.firmId, arguments.user, current, "approved for signing" );
		}

		return get( arguments.firmId, arguments.user, current.id );
	}

	/** Take an approved will back to draft, to change it. The approval is dropped. */
	struct function redraft( required numeric firmId, required struct user, required numeric id, required numeric version ){
		var current = requireWill( arguments.firmId, arguments.user, arguments.id );

		transaction {
			variables.walls.requireOpen( arguments.firmId, current.matterId, variables.ERROR, "change this will" );
			requireStatus( arguments.firmId, current.id, [ "approved" ], "Only an approved will that has not been signed can go back to draft." );
			variables.wills.updateInFirm( arguments.firmId, current.id, arguments.version, {
				"status"           : "draft",
				"approvedAt"       : "",
				"approvedByUserId" : 0,
				"approvedByName"   : "",
				"approvalNote"     : ""
			} );
			note( arguments.firmId, arguments.user, current, "taken back to draft" );
		}

		return get( arguments.firmId, arguments.user, current.id );
	}

	/** @input signedOn, signedAtPlace?, witnessNames?, signingNote? */
	struct function sign(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = requireWill( arguments.firmId, arguments.user, arguments.id );
		var data    = variables.input.fields(
			arguments.input,
			[
				{ name : "signedOn", day : "past", mandatory : true },
				{ name : "signedAtPlace", max : 255 },
				{ name : "witnessNames", max : 500 },
				{ name : "signingNote", max : 1000 }
			],
			variables.ERROR
		);

		data[ "status" ] = "signed";

		transaction {
			variables.walls.requireOpen( arguments.firmId, current.matterId, variables.ERROR, "record the signing" );
			requireStatus( arguments.firmId, current.id, [ "approved" ], "Only an approved will can be recorded as signed." );
			variables.wills.updateInFirm( arguments.firmId, current.id, arguments.version, data );
			note( arguments.firmId, arguments.user, current, "signed" );
		}

		return get( arguments.firmId, arguments.user, current.id );
	}

	/**
	 * A will that no longer counts: replaced, revoked, or a draft that went
	 * nowhere. Allowed on a closed matter, because it is often learned later.
	 *
	 * @input retiredOn, reason
	 */
	struct function retire(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = requireWill( arguments.firmId, arguments.user, arguments.id );
		var onDay   = variables.clock.readPastDay( reader.valueOf( arguments.input, "retiredOn" ), "retiredOn", variables.ERROR );
		var reason  = reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 1000, variables.ERROR, true );

		if ( len( current.signedOn ) && compare( onDay, current.signedOn ) < 0 ) {
			invalid( "retiredOn", "This will was signed on #current.signedOn#." );
		}

		transaction {
			requireStatus( arguments.firmId, current.id, [ "draft", "approved", "signed" ], "This will has already been retired." );
			variables.wills.updateInFirm( arguments.firmId, current.id, arguments.version, { "status" : "retired", "retiredOn" : onDay, "retiredReason" : reason } );
			note( arguments.firmId, arguments.user, current, "retired" );
		}

		return get( arguments.firmId, arguments.user, current.id );
	}

	/**
	 * Fill a document template from the answers: a .docx and a PDF on the
	 * will's matter. The will itself does not change.
	 *
	 * Not for a signed or retired will: a fresh copy with the same words could
	 * be taken for the original.
	 *
	 * @input templateId, and as TemplateService.generate(), without matterId
	 * @return { document, run }
	 */
	struct function generate( required numeric firmId, required struct user, required struct will, required struct input ){
		if ( !listFind( "draft,approved", arguments.will.status ) ) {
			invalid( "status", "Only a draft or approved will can be put into a document. Use the signed original." );
		}

		var given = duplicate( arguments.input );

		given[ "matterId" ] = arguments.will.matterId;

		return variables.templates.generate(
			arguments.firmId,
			arguments.user,
			reader.readId( reader.valueOf( arguments.input, "templateId" ), "templateId", variables.ERROR ),
			given,
			{ "will" : { "reference" : { "id" : arguments.will.id, "version" : arguments.will.version }, "values" : variables.mergeFields.valuesOf( arguments.will ) } }
		);
	}

	/**
	 * The exact document version that is the signed will: usually a scan,
	 * uploaded after signing. A later version of the document does not move
	 * it. Allowed on a closed matter. Changing it is refused during a legal hold.
	 *
	 * @input documentId (a document of the will's matter), documentVersionId? (the latest when not given)
	 */
	struct function linkSigned(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current    = requireWill( arguments.firmId, arguments.user, arguments.id );
		var document   = variables.documents.get( arguments.firmId, arguments.user, reader.readId( reader.valueOf( arguments.input, "documentId" ), "documentId", variables.ERROR ) );
		var versionId  = reader.readId( reader.valueOf( arguments.input, "documentVersionId" ), "documentVersionId", variables.ERROR );

		if ( document.isEmpty() || document.matterId != current.matterId ) {
			invalid( "documentId", "Choose a document of this will's matter." );
		}

		var chosen = document.versions.filter( ( v ) => versionId == 0 || v.id == versionId );

		if ( chosen.isEmpty() ) {
			invalid( "documentVersionId", "That is not a version of this document." );
		}

		transaction {
			requireStatus( arguments.firmId, current.id, [ "signed", "retired" ], "Record the signing first." );

			if ( current.signedDocumentVersionId > 0 ) {
				variables.holds.requireNotHeld( arguments.firmId, [ current.matterId ] );
			}

			variables.wills.updateInFirm( arguments.firmId, current.id, arguments.version, { "signedDocumentVersionId" : chosen[ 1 ].id } );
			note( arguments.firmId, arguments.user, current, "linked to #document.title#, version #chosen[ 1 ].versionNumber#" );
		}

		return get( arguments.firmId, arguments.user, current.id );
	}

	/* ----------------------------------------------------------- internals */

	/**
	 * What approval has to settle: `{ key, message, blocking }`. A blocking
	 * one must be fixed; any other needs the approver's note.
	 */
	private array function issuesOf( required struct will ){
		var found = [];

		for ( var gift in arguments.will.gifts ) {
			if ( len( gift.conditionText ) && !len( gift.ifFails ) ) {
				found.append( { "key" : "gift_condition", "message" : "The gift to #gift.recipientName# has a condition. Say what happens if it is not met.", "blocking" : true } );
			}
		}

		for ( var share in arguments.will.residue ) {
			if ( len( share.conditionText ) && !len( share.ifFails ) ) {
				found.append( { "key" : "residue_condition", "message" : "The share of #share.recipientName# has a condition. Say what happens if it is not met.", "blocking" : true } );
			}
		}

		if ( !arguments.will.residue.isEmpty() && !isWhole( arguments.will.residue ) ) {
			found.append( { "key" : "residue_total", "message" : "The shares of the residue do not add up to exactly the whole.", "blocking" : true } );
		}

		// A codicil only changes a will, so it need not cover these.
		if ( arguments.will.kind == "will" ) {
			if ( arguments.will.residue.isEmpty() ) {
				found.append( { "key" : "no_residue", "message" : "Nothing says who takes what is left after the gifts.", "blocking" : false } );
			}

			if ( !arguments.will.appointments.some( ( a ) => a.role == "executor" ) ) {
				found.append( { "key" : "no_executor", "message" : "No executor is named.", "blocking" : false } );
			}
		}

		return found;
	}

	/** Exactly, in whole numbers: three shares of 1/3 are the whole, and three of 33/100 are not. */
	private boolean function isWhole( required array shares ){
		var top    = createObject( "java", "java.math.BigInteger" ).init( "0" );
		var bottom = createObject( "java", "java.math.BigInteger" ).init( "1" );

		for ( var share in arguments.shares ) {
			var n = createObject( "java", "java.math.BigInteger" ).init( toString( share.shareNumerator ) );
			var d = createObject( "java", "java.math.BigInteger" ).init( toString( share.shareDenominator ) );

			top    = top.multiply( d ).add( n.multiply( bottom ) );
			bottom = bottom.multiply( d );
		}

		return top.compareTo( bottom ) == 0;
	}

	/** The lists that were sent, checked: any of appointments, gifts, residue. */
	private struct function readRows( required numeric firmId, required struct input ){
		var found = {};

		for ( var listName in [ "appointments", "gifts", "residue" ] ) {
			if ( !structKeyExists( arguments.input, listName ) ) {
				continue;
			}

			var given = arguments.input[ listName ];

			if ( isNull( given ) || !isArray( given ) || given.len() > variables.MAX_ROWS ) {
				invalid( listName, "Send a list of at most #variables.MAX_ROWS#." );
			}

			var rows = [];

			for ( var row in given ) {
				if ( isNull( row ) || !isStruct( row ) ) {
					invalid( listName, "Send a list of records." );
				}

				try {
					rows.append( readRow( arguments.firmId, listName, row ) );
				} catch ( "Estates.InvalidWill" e ) {
					// The field is inside a list, so name the list and the place in it.
					invalid( listName, "Line #rows.len() + 1#: #e.message#" );
				}
			}

			found[ listName ] = rows;
		}

		return found;
	}

	private struct function readRow( required numeric firmId, required string listName, required struct row ){
		var dependsOn = [ { name : "conditionText", max : 1000 }, { name : "ifFails", max : 1000 } ];
		var data      = {};

		if ( arguments.listName == "appointments" ) {
			data = variables.input.fields( arguments.row, [ { name : "role", choices : variables.ROLES }, { name : "note", max : 1000 } ], variables.ERROR );
			structAppend( data, variables.input.person( arguments.firmId, arguments.row, "personName", variables.ERROR ) );
			return data;
		}

		data = variables.input.fields( arguments.row, dependsOn, variables.ERROR );
		structAppend( data, variables.input.person( arguments.firmId, arguments.row, "recipientName", variables.ERROR ) );

		if ( arguments.listName == "residue" ) {
			data[ "shareNumerator" ]   = readPart( arguments.row, "shareNumerator" );
			data[ "shareDenominator" ] = readPart( arguments.row, "shareDenominator" );

			if ( data.shareNumerator > data.shareDenominator ) {
				invalid( "shareNumerator", "A share cannot be more than the whole." );
			}

			return data;
		}

		var amount = reader.valueOf( arguments.row, "amount" );

		data[ "kind" ]        = reader.readChoice( reader.valueOf( arguments.row, "kind" ), variables.GIFT_KINDS, "kind", variables.ERROR );
		data[ "description" ] = reader.readText( reader.valueOf( arguments.row, "description" ), "description", 2000, variables.ERROR, true );
		data[ "amount" ]      = data.kind != "money" && isSimpleValue( amount ) && !len( amount ) ? "" : variables.money.read( amount, "amount", variables.ERROR );

		return data;
	}

	/** One side of a fraction: 1 to 10000. */
	private numeric function readPart( required struct row, required string field ){
		var given = reader.valueOf( arguments.row, arguments.field );

		if ( !isSimpleValue( given ) || !reFind( "^[0-9]{1,5}(\.0)?$", trim( given ) ) || val( given ) < 1 || val( given ) > 10000 ) {
			invalid( arguments.field, "Give the share as two whole numbers, such as 1 of 3." );
		}

		return val( given );
	}

	private function saveRows( required numeric firmId, required numeric willId, required struct rows ){
		for ( var listName in arguments.rows ) {
			variables[ listName ].replaceAll( arguments.firmId, arguments.willId, arguments.rows[ listName ] );
		}
	}

	private struct function requireWill( required numeric firmId, required struct user, required numeric id ){
		var found = get( arguments.firmId, arguments.user, arguments.id );

		if ( found.isEmpty() ) {
			throw( type = "Estates.NotFound", message = "No such will." );
		}

		return found;
	}

	/** Lock the will and check its status as committed now. Call inside a `transaction`. */
	private function requireStatus( required numeric firmId, required numeric id, required array allowed, required string message ){
		variables.wills.lockRow( arguments.firmId, arguments.id );

		if ( !arguments.allowed.find( variables.wills.findInFirm( arguments.firmId, arguments.id ).status ) ) {
			invalid( "status", arguments.message );
		}
	}

	private function note( required numeric firmId, required struct user, required struct will, required string step ){
		variables.timeline.add(
			arguments.firmId,
			arguments.will.matterId,
			"will",
			"#arguments.will.kind == 'will' ? 'Will' : 'Codicil'# of #arguments.will.testatorName# #arguments.step#",
			"",
			val( arguments.user.id ),
			arguments.user.name
		);
	}

	private function invalid( required string field, required string message ){
		throw( type = variables.ERROR, message = arguments.message, extendedInfo = arguments.field );
	}

}
