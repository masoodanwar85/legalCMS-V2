/**
 * Disbursements (plan module C03): costs paid out for a matter, and who paid
 * them.
 *
 * - Paid by the firm: billed to the client once, on one invoice.
 * - Paid from the trust account or by the client directly: recorded so the
 *   matter's costs are complete, and never billed. The client's money already
 *   paid them; billing them as well would recover them twice. (Trust
 *   accounting itself comes with group 13; nothing here moves trust money.)
 * - GST is worked out at the firm's rate unless the amount is given, since a
 *   supplier's tax invoice is what counts. Whether a cost carries GST when
 *   passed on is the firm's call; it is not decided here.
 * - Changed, written off or given a receipt only while unbilled.
 */
component singleton {

	property name="disbursements" inject="DisbursementRepository@billing";
	property name="receipts"      inject="DisbursementDocumentRepository@billing";
	property name="documents"     inject="DocumentRepository@documents";
	property name="walls"         inject="MatterAccessService@matters";
	property name="reader"        inject="ValueReader@clients";
	property name="money"         inject="Money@billing";
	property name="clock"         inject="Clock@billing";
	property name="settings"      inject="coldbox:moduleSettings:billing";

	variables.ERROR     = "Billing.InvalidDisbursement";
	variables.STATE     = "Billing.InvalidState";
	variables.PAID_FROM = [ "firm", "trust", "client" ];
	variables.TAX_CODES = [ "gst", "gst_free" ];
	variables.STATES    = [ "unbilled", "reserved", "billed", "written_off", "not_billable" ];

	numeric function count( required numeric firmId, required struct user, required struct input ){
		return variables.disbursements.countSearch( arguments.firmId, val( arguments.user.id ), cleanFilters( arguments.input ) );
	}

	/** @input matterId, state */
	array function list( required numeric firmId, required struct user, required struct input, numeric limit = 25, numeric offset = 0 ){
		return variables.disbursements.search( arguments.firmId, val( arguments.user.id ), cleanFilters( arguments.input ), arguments.limit, arguments.offset );
	}

	/** The disbursement with its receipts, or {} when it is not there or not visible. */
	struct function get( required numeric firmId, required struct user, required numeric id ){
		var found = arguments.id > 0 ? variables.disbursements.findDetailed( arguments.firmId, arguments.id ) : {};

		if ( found.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, found.matterId ) ) {
			return {};
		}

		found[ "documents" ] = variables.receipts.forDisbursement( arguments.firmId, found.id );

		return found;
	}

	/** @input matterId, incurredOn, description, amountExGst, paidFrom, and optionally supplier, taxCode (gst), gstAmount */
	struct function create( required numeric firmId, required struct user, required struct input ){
		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );

		if ( matterId == 0 ) {
			throw( type = variables.ERROR, message = "This field is required.", extendedInfo = "matterId" );
		}

		var matter = variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );

		if ( matter.status == "closed" ) {
			throw( type = variables.ERROR, message = "This matter is closed. Reopen it to record a disbursement.", extendedInfo = "matterId" );
		}

		var data = clean( arguments.input, {} );

		data[ "matterId" ]        = matterId;
		data[ "status" ]          = "open";
		data[ "createdByUserId" ] = val( arguments.user.id );
		data[ "createdByName" ]   = arguments.user.name;

		var made = variables.disbursements.insert( arguments.firmId, data );

		return get( arguments.firmId, arguments.user, made.id );
	}

	/** Only while unbilled. Any of the create fields but the matter. */
	struct function update(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = requireUnbilled( arguments.firmId, arguments.user, arguments.id );

		variables.disbursements.updateInFirm( arguments.firmId, current.id, arguments.version, clean( arguments.input, current ) );

		return get( arguments.firmId, arguments.user, current.id );
	}

	struct function writeOff(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = requireUnbilled( arguments.firmId, arguments.user, arguments.id );

		variables.disbursements.updateInFirm( arguments.firmId, current.id, arguments.version, {
			"status"         : "written_off",
			"writeOffReason" : reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 500, variables.ERROR, true )
		} );

		return get( arguments.firmId, arguments.user, current.id );
	}

	/**
	 * Link the receipt or tax invoice behind it: a document of the same matter.
	 *
	 * @input documentId
	 */
	struct function attach( required numeric firmId, required struct user, required numeric id, required struct input ){
		var current    = get( arguments.firmId, arguments.user, arguments.id );
		var documentId = reader.readId( reader.valueOf( arguments.input, "documentId" ), "documentId", variables.ERROR );

		if ( current.isEmpty() ) {
			throw( type = "Billing.NotFound", message = "No such disbursement." );
		}

		var document = documentId > 0 ? variables.documents.findInFirm( arguments.firmId, documentId ) : {};

		if ( document.isEmpty() || document.matterId != current.matterId ) {
			throw( type = variables.ERROR, message = "Choose a document of this matter.", extendedInfo = "documentId" );
		}

		variables.receipts.insert( arguments.firmId, { "disbursementId" : current.id, "documentId" : documentId } );

		return get( arguments.firmId, arguments.user, current.id );
	}

	/* ----------------------------------------------------------- internals */

	/**
	 * @current {} for a new one; otherwise only the fields given change, and
	 *          the GST is worked out again from what results.
	 */
	private struct function clean( required struct input, required struct current ){
		var creating = arguments.current.isEmpty();
		var given    = arguments.input;
		var data     = {};

		if ( creating || structKeyExists( given, "incurredOn" ) ) {
			data[ "incurredOn" ] = reader.readDate( reader.valueOf( given, "incurredOn" ), "incurredOn", variables.ERROR, true );

			if ( compare( data.incurredOn, variables.clock.today() ) > 0 ) {
				throw( type = variables.ERROR, message = "A disbursement cannot be for a day that has not happened.", extendedInfo = "incurredOn" );
			}
		}

		if ( creating || structKeyExists( given, "description" ) ) {
			data[ "description" ] = reader.readText( reader.valueOf( given, "description" ), "description", 500, variables.ERROR, true );
		}

		if ( creating || structKeyExists( given, "supplier" ) ) {
			data[ "supplier" ] = reader.readText( reader.valueOf( given, "supplier" ), "supplier", 255, variables.ERROR );
		}

		if ( creating || structKeyExists( given, "paidFrom" ) ) {
			data[ "paidFrom" ] = reader.readChoice( reader.valueOf( given, "paidFrom" ), variables.PAID_FROM, "paidFrom", variables.ERROR );
		}

		var amountExGst = creating || structKeyExists( given, "amountExGst" )
			? variables.money.read( reader.valueOf( given, "amountExGst" ), "amountExGst", variables.ERROR )
			: arguments.current.amountExGst;
		var taxCode = creating || structKeyExists( given, "taxCode" )
			? reader.readChoice( reader.valueOf( given, "taxCode", "gst" ), variables.TAX_CODES, "taxCode", variables.ERROR )
			: arguments.current.taxCode;
		var gstGiven = trim( toString( reader.valueOf( given, "gstAmount" ) ) );
		var gst      = "0.00";

		if ( taxCode == "gst" ) {
			gst = len( gstGiven )
				? variables.money.read( gstGiven, "gstAmount", variables.ERROR, true )
				: variables.money.gstOn( amountExGst, variables.settings.gstRatePercent );
		} else if ( len( gstGiven ) && !variables.money.isZero( variables.money.read( gstGiven, "gstAmount", variables.ERROR, true ) ) ) {
			throw( type = variables.ERROR, message = "A GST-free disbursement has no GST.", extendedInfo = "gstAmount" );
		}

		data[ "amountExGst" ] = amountExGst;
		data[ "taxCode" ]     = taxCode;
		data[ "gstAmount" ]   = gst;

		return data;
	}

	private struct function requireUnbilled( required numeric firmId, required struct user, required numeric id ){
		var current = get( arguments.firmId, arguments.user, arguments.id );

		if ( current.isEmpty() ) {
			throw( type = "Billing.NotFound", message = "No such disbursement." );
		}

		if ( current.status != "open" || len( current.invoiceId ) ) {
			throw( type = variables.STATE, message = "Only a disbursement that is not on an invoice and not written off can be changed." );
		}

		return current;
	}

	private struct function cleanFilters( required struct input ){
		var filters  = {};
		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );
		var state    = reader.valueOf( arguments.input, "state" );

		if ( matterId > 0 ) {
			filters[ "matterId" ] = matterId;
		}

		if ( len( state ) ) {
			filters[ "state" ] = reader.readChoice( state, variables.STATES, "state", variables.ERROR );
		}

		return filters;
	}

}
