/**
 * Clients: the contacts the firm acts for (plan A05).
 *
 * One client record per contact, with a client number unique in the firm.
 * The number comes from the firm's `client` sequence in Setup, unless one is
 * given: a firm moving from another system keeps its existing numbers. Once
 * set, a client number does not change; matters and correspondence quote it.
 *
 * A client is never deleted. When the firm stops acting, the client becomes
 * `former` (with the date), and stays for conflict checks.
 */
component singleton {

	property name="clientRecords"  inject="ClientRepository@clients";
	property name="contactRecords" inject="ContactRepository@clients";
	property name="setupService"   inject="SetupService@setup";
	property name="merges"         inject="ContactMergeRepository@clients";

	variables.STATUS_LIST = [ "active", "former" ];

	numeric function count( required numeric firmId, struct filters = {} ){
		return variables.clientRecords.countSearch( arguments.firmId, cleanFilters( arguments.filters ) );
	}

	/**
	 * A page of clients with their contact's name.
	 *
	 * @filters q (client number or name), status
	 */
	array function list(
		required numeric firmId,
		struct filters = {},
		numeric limit  = 25,
		numeric offset = 0
	){
		return variables.clientRecords.search(
			arguments.firmId,
			cleanFilters( arguments.filters ),
			arguments.limit,
			arguments.offset
		);
	}

	/**
	 * One client with a summary of its contact, or an empty struct.
	 */
	struct function get( required numeric firmId, required numeric id ){
		var record = variables.clientRecords.findInFirm( arguments.firmId, arguments.id );

		if ( record.isEmpty() ) {
			return {};
		}

		var contact = variables.contactRecords.findInFirm( arguments.firmId, record.contactId );

		record[ "contact" ] = {
			"id"          : contact.id,
			"kind"        : contact.kind,
			"displayName" : contact.displayName,
			"status"      : contact.status
		};

		return record;
	}

	/**
	 * Make a contact a client.
	 *
	 * @input contactId, and optionally clientNumber, openedOn (yyyy-mm-dd,
	 *        default today), notes.
	 *
	 * @throws Clients.InvalidClient (field in extendedInfo)
	 * @throws Clients.AlreadyExists the contact is already a client
	 * @throws Records.AlreadyExists the client number is taken
	 */
	struct function create( required numeric firmId, required struct input ){
		var contactId = arguments.input.contactId ?: "";

		if ( !isSimpleValue( contactId ) || !reFind( "^[0-9]+$", contactId ) ) {
			invalid( "contactId", "Choose a contact." );
		}

		// Another firm's contact reads as "no such", the same as one that never existed.
		var contact = variables.contactRecords.findInFirm( arguments.firmId, val( contactId ) );

		if ( contact.isEmpty() ) {
			invalid( "contactId", "Choose a contact of this firm." );
		}

		if ( contact.status == "archived" ) {
			invalid( "contactId", "That contact is archived. Make it active first." );
		}

		var existing = variables.clientRecords.forContacts( arguments.firmId, [ contact.id ] );

		if ( !existing.isEmpty() ) {
			throw(
				type         = "Clients.AlreadyExists",
				message      = "#contact.displayName# is already a client (#existing[ toString( contact.id ) ].clientNumber#).",
				extendedInfo = "contactId"
			);
		}

		var data = {
			"contactId" : contact.id,
			"status"    : "active",
			"openedOn"  : cleanDate( arguments.input.openedOn ?: "", "openedOn" ),
			"notes"     : cleanNotes( arguments.input )
		};

		if ( !len( data.openedOn ) ) {
			data[ "openedOn" ] = dateFormat( now(), "yyyy-mm-dd" );
		}

		return save( arguments.firmId, data, cleanNumber( arguments.input.clientNumber ?: "" ) );
	}

	/**
	 * Make a contact a client as the firm's old records have them: a client
	 * already former, or from years ago. For an import only.
	 *
	 * @input contactId, status ("active" or "former"), and optionally
	 *        clientNumber, openedOn, closedOn. A date the old records do not
	 *        give is today's.
	 *
	 * @throws as `create` does
	 */
	struct function bringOver( required numeric firmId, required struct input ){
		var contact = variables.contactRecords.findInFirm( arguments.firmId, val( arguments.input.contactId ) );

		if ( contact.isEmpty() ) {
			invalid( "contactId", "Choose a contact of this firm." );
		}

		if ( !variables.STATUS_LIST.find( arguments.input.status ) ) {
			invalid( "status", "Choose active or former." );
		}

		var today    = dateFormat( now(), "yyyy-mm-dd" );
		var isFormer = arguments.input.status == "former";
		var opened   = cleanDate( arguments.input.openedOn ?: "", "openedOn" );
		var closed   = isFormer ? cleanDate( arguments.input.closedOn ?: "", "closedOn" ) : "";

		if ( isFormer && !len( closed ) ) {
			closed = today;
		}

		if ( !len( opened ) ) {
			opened = isFormer ? closed : today;
		}

		if ( isFormer && compare( closed, opened ) < 0 ) {
			invalid( "closedOn", "Cannot be before the date the client was opened." );
		}

		return save(
			arguments.firmId,
			{
				"contactId" : contact.id,
				"status"    : arguments.input.status,
				"openedOn"  : opened,
				"closedOn"  : closed,
				"notes"     : ""
			},
			cleanNumber( arguments.input.clientNumber ?: "" )
		);
	}

	/** The client record of a contact. @throws Clients.NotFound when it has none */
	numeric function idForContact( required numeric firmId, required numeric contactId ){
		var found = variables.clientRecords.forContacts( arguments.firmId, [ arguments.contactId ] );

		if ( found.isEmpty() ) {
			throw( type = "Clients.NotFound", message = "That contact is not a client." );
		}

		return found[ toString( arguments.contactId ) ].id;
	}

	/** Whether a client number has the right shape. */
	boolean function isUsableNumber( required string given ){
		return len( arguments.given ) <= 40 && reFind( "^[A-Za-z0-9/\-\.]+$", arguments.given ) > 0;
	}

	/**
	 * @input any of status ("active" or "former"), openedOn, closedOn, notes.
	 *        Becoming former without a closedOn closes it today; becoming
	 *        active again clears it. The client number cannot be changed.
	 *
	 * @throws Clients.NotFound, Clients.InvalidClient, Persistence.Stale
	 */
	struct function update(
		required numeric firmId,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = variables.clientRecords.findInFirm( arguments.firmId, arguments.id );

		if ( current.isEmpty() ) {
			throw( type = "Clients.NotFound", message = "No such client." );
		}

		if ( structKeyExists( arguments.input, "clientNumber" )
			&& isSimpleValue( arguments.input.clientNumber )
			&& trim( arguments.input.clientNumber ) != current.clientNumber
		) {
			invalid( "clientNumber", "A client number cannot be changed once given." );
		}

		var data = {};

		if ( structKeyExists( arguments.input, "status" ) ) {
			var status = isSimpleValue( arguments.input.status ) ? lCase( trim( arguments.input.status ) ) : "";

			if ( !variables.STATUS_LIST.find( status ) ) {
				invalid( "status", "Choose active or former." );
			}

			data[ "status" ] = status;
		}

		if ( structKeyExists( arguments.input, "openedOn" ) ) {
			data[ "openedOn" ] = cleanDate( arguments.input.openedOn, "openedOn" );

			if ( !len( data.openedOn ) ) {
				invalid( "openedOn", "This field is required." );
			}
		}

		if ( structKeyExists( arguments.input, "closedOn" ) ) {
			data[ "closedOn" ] = cleanDate( arguments.input.closedOn, "closedOn" );
		}

		if ( structKeyExists( arguments.input, "notes" ) ) {
			data[ "notes" ] = cleanNotes( arguments.input );
		}

		var finalStatus = structKeyExists( data, "status" ) ? data.status : current.status;
		var closedNow   = structKeyExists( data, "closedOn" ) ? data.closedOn : current.closedOn;

		if ( finalStatus == "former" && !len( closedNow ) ) {
			data[ "closedOn" ] = dateFormat( now(), "yyyy-mm-dd" );
		}

		if ( finalStatus == "active" ) {
			data[ "closedOn" ] = "";
		}

		var opened = structKeyExists( data, "openedOn" ) ? data.openedOn : current.openedOn;
		var closed = structKeyExists( data, "closedOn" ) ? data.closedOn : current.closedOn;

		if ( len( closed ) && compare( closed, opened ) < 0 ) {
			invalid( "closedOn", "Cannot be before the date the client was opened." );
		}

		variables.clientRecords.updateInFirm( arguments.firmId, arguments.id, arguments.version, data );

		return get( arguments.firmId, arguments.id );
	}

	/* ----------------------------------------------------------- internals */

	private string function cleanNumber( required any given ){
		if ( !isSimpleValue( arguments.given ) ) {
			invalid( "clientNumber", "Must be text." );
		}

		var number = trim( arguments.given );

		if ( len( number ) && !isUsableNumber( number ) ) {
			invalid( "clientNumber", "Use up to 40 letters, digits, / - or . only." );
		}

		return number;
	}

	/** @number "" for the firm's next one */
	private struct function save( required numeric firmId, required struct data, required string number ){
		var values  = duplicate( arguments.data );
		var created = {};

		if ( len( arguments.number ) && variables.merges.isRetiredNumber( arguments.firmId, arguments.number ) ) {
			throw(
				type         = "Clients.AlreadyExists",
				message      = "That number belonged to a client who was merged into another. Choose a different one.",
				extendedInfo = "clientNumber"
			);
		}

		// One transaction: if the insert fails, the number taken from the
		// sequence is given back rather than skipped.
		transaction {
			values[ "clientNumber" ] = len( arguments.number )
				? arguments.number
				: variables.setupService.nextNumber( arguments.firmId, "client" );

			// A number typed in years ago can be one the sequence only now reaches.
			while ( !len( arguments.number ) && variables.merges.isRetiredNumber( arguments.firmId, values.clientNumber ) ) {
				values[ "clientNumber" ] = variables.setupService.nextNumber( arguments.firmId, "client" );
			}

			created = variables.clientRecords.insert( arguments.firmId, values );
		}

		return get( arguments.firmId, created.id );
	}

	private struct function cleanFilters( required struct filters ){
		var cleaned = { "q" : "", "status" : "" };

		for ( var name in cleaned ) {
			if ( structKeyExists( arguments.filters, name ) && isSimpleValue( arguments.filters[ name ] ) ) {
				cleaned[ name ] = trim( arguments.filters[ name ] );
			}
		}

		if ( len( cleaned.status ) && !variables.STATUS_LIST.findNoCase( cleaned.status ) ) {
			cleaned.status = "none";
		}

		cleaned.q = left( cleaned.q, 100 );

		return cleaned;
	}

	private string function cleanNotes( required struct input ){
		var notes = arguments.input.notes ?: "";

		if ( !isSimpleValue( notes ) ) {
			invalid( "notes", "Must be text." );
		}

		if ( len( notes ) > 5000 ) {
			invalid( "notes", "Must be 5000 characters or fewer." );
		}

		return trim( notes );
	}

	private string function cleanDate( required any given, required string field ){
		if ( !isSimpleValue( arguments.given ) ) {
			invalid( arguments.field, "Must be a date (yyyy-mm-dd)." );
		}

		var text = trim( arguments.given );

		if ( !len( text ) ) {
			return "";
		}

		if ( !reFind( "^\d{4}-\d{2}-\d{2}$", text ) ) {
			invalid( arguments.field, "Must be a date (yyyy-mm-dd)." );
		}

		var parts   = listToArray( text, "-" );
		var monthNo = val( parts[ 2 ] );
		var dayNo   = val( parts[ 3 ] );

		if ( monthNo < 1 || monthNo > 12 || dayNo < 1 || dayNo > daysInMonth( createDate( val( parts[ 1 ] ), monthNo, 1 ) ) ) {
			invalid( arguments.field, "That date does not exist." );
		}

		return text;
	}

	private function invalid( required string field, required string message ){
		throw( type = "Clients.InvalidClient", message = arguments.message, extendedInfo = arguments.field );
	}

}
