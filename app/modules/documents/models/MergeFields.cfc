/**
 * The approved merge fields: the only values a template can put into a
 * document, and where each comes from.
 *
 * A template names a field (`{{matter.title}}`); it never names a table, a
 * column or a query. Adding a field is a change here, reviewed like any other
 * code, so what a template can reach is always this list.
 *
 * Three sorts:
 *
 *   text     `{{matter.title}}`
 *   yes/no   `{{#if clients.many}}`: only for conditions
 *   list     `{{#each clients}} {{item.name}} {{/each}}`, with the item
 *            fields listed against it
 *
 * A module that depends on this one can bring fields of its own under one
 * prefix (`will.`), with register(). Their values are handed to
 * TemplateService.generate() by that module, because only it knows the record
 * they come from.
 *
 * plus `input.<name>`: text typed by the person generating the document
 * (an executor's name, a gift), letters and digits only in the name.
 */
component singleton {

	property name="firms"       inject="FirmService@core";
	property name="matterReads" inject="MatterService@matters";

	variables.TEXT = {
		"firm.name"           : "The firm's name",
		"matter.number"       : "The matter number",
		"matter.title"        : "The matter title",
		"matter.description"  : "The matter description",
		"matter.openedOn"     : "The day the matter was opened (yyyy-mm-dd)",
		"matter.practiceArea" : "The matter's practice area",
		"matter.type"         : "The matter's type",
		"matter.responsible"  : "The responsible lawyer's name",
		"client.name"         : "The primary client's name",
		"client.number"       : "The primary client's number",
		"today"               : "Today's date (yyyy-mm-dd, Sydney)",
		"today.long"          : "Today's date written out, e.g. 16 December 2026",
		"user.name"           : "The name of the person generating the document"
	};

	variables.FLAGS = {
		"clients.many"   : "The matter has more than one client",
		"client.company" : "The primary client is an organisation"
	};

	variables.LISTS = {
		"clients" : { "label" : "The matter's clients, primary first", "items" : [ "name", "number", "kind" ] },
		"team"    : { "label" : "The matter's team", "items" : [ "name", "role" ] }
	};

	variables.INPUT_NAME = "^input\.[a-zA-Z][a-zA-Z0-9]{0,39}$";

	variables.SOURCES = {};

	/**
	 * Add another module's fields. Call it in the module's onLoad.
	 *
	 * @source what every name starts with: "will" for `will.name`
	 * @fields { text, flags, lists, refusal }: as above; `refusal` is said when
	 *         a template that uses them is generated without their values
	 */
	function register( required string source, required struct fields ){
		structAppend( variables.TEXT, arguments.fields.text );
		structAppend( variables.FLAGS, arguments.fields.flags );
		structAppend( variables.LISTS, arguments.fields.lists );
		variables.SOURCES[ arguments.source ] = arguments.fields.refusal;

		return this;
	}

	/** The registered sources a template's or clause's text takes fields from. */
	array function sourcesIn( required string body ){
		var found = [];

		for ( var source in variables.SOURCES ) {
			if ( reFindNoCase( "\{\{\s*(##[a-z]+\s+)?#source#\.", arguments.body ) ) {
				found.append( source );
			}
		}

		return found;
	}

	string function refusalFor( required string source ){
		return variables.SOURCES[ arguments.source ];
	}

	string function listNames(){
		return listSort( structKeyList( variables.LISTS ), "textnocase" ).listChangeDelims( ", " );
	}

	/** The catalogue, for the template editor. */
	struct function catalogue(){
		return { "text" : variables.TEXT, "flags" : variables.FLAGS, "lists" : variables.LISTS, "inputPattern" : "input.<letters and digits>" };
	}

	/** text, flag, list, input or "" (unknown) */
	string function sortOf( required string name ){
		if ( structKeyExists( variables.TEXT, arguments.name ) ) {
			return "text";
		}

		if ( structKeyExists( variables.FLAGS, arguments.name ) ) {
			return "flag";
		}

		if ( structKeyExists( variables.LISTS, arguments.name ) ) {
			return "list";
		}

		if ( reFind( variables.INPUT_NAME, arguments.name ) ) {
			return "input";
		}

		return "";
	}

	boolean function isItemField( required string list, required string field ){
		return structKeyExists( variables.LISTS, arguments.list ) && variables.LISTS[ arguments.list ].items.find( arguments.field ) > 0;
	}

	/**
	 * Every value the catalogue holds for this matter, plus the typed inputs.
	 * The caller has checked the user may see the matter.
	 *
	 * @inputs { name : text } for `input.<name>`
	 * @throws Templates.InvalidInput for an input that is not text or is too long
	 */
	struct function valuesFor( required numeric firmId, required struct user, required numeric matterId, required struct inputs ){
		var matter = variables.matterReads.get( arguments.firmId, arguments.user, arguments.matterId );

		if ( matter.isEmpty() ) {
			throw( type = "Matters.NotFound", message = "No such matter." );
		}

		var firm        = variables.firms.getFirmById( arguments.firmId );
		// Today where the firm practises: NSW. A document's date is a local day.
		var today       = dateTimeFormat( now(), "yyyy-mm-dd", "Australia/Sydney" );
		var responsible = "";

		for ( var member in matter.team ) {
			if ( member.role == "responsible" && !len( responsible ) ) {
				responsible = member.name;
			}
		}

		var clientList = [];

		// Not `client`: that is a ColdFusion scope.
		for ( var clientRecord in matter.clients ) {
			clientList.append( {
				"name"   : toString( clientRecord.name ),
				"number" : toString( clientRecord.clientNumber ),
				"kind"   : toString( clientRecord.kind )
			} );
		}

		var teamList = [];

		for ( var teammate in matter.team ) {
			teamList.append( { "name" : toString( teammate.name ), "role" : toString( teammate.role ) } );
		}

		var values = {};

		values[ "firm.name" ]           = isNull( firm ) ? "" : toString( firm.getName() );
		values[ "matter.number" ]       = toString( matter.matterNumber );
		values[ "matter.title" ]        = toString( matter.title );
		values[ "matter.description" ]  = toString( matter.description );
		values[ "matter.openedOn" ]     = toString( matter.openedOn );
		values[ "matter.practiceArea" ] = toString( matter.areaName );
		values[ "matter.type" ]         = toString( matter.typeName );
		values[ "matter.responsible" ]  = responsible;
		values[ "client.name" ]         = clientList.isEmpty() ? "" : clientList[ 1 ].name;
		values[ "client.number" ]       = clientList.isEmpty() ? "" : clientList[ 1 ].number;
		values[ "today" ]               = today;
		values[ "today.long" ]          = longDate( today );
		values[ "user.name" ]           = toString( arguments.user.name );
		values[ "clients.many" ]        = clientList.len() > 1;
		values[ "client.company" ]      = !clientList.isEmpty() && clientList[ 1 ].kind == "organisation";
		values[ "clients" ]             = clientList;
		values[ "team" ]                = teamList;

		var count = 0;

		for ( var key in arguments.inputs ) {
			count++;

			var name  = "input." & key;
			var given = arguments.inputs[ key ];

			if ( count > 50 || !reFind( variables.INPUT_NAME, name ) ) {
				throw( type = "Templates.InvalidInput", message = "Input names are letters and digits, at most 50 of them.", extendedInfo = "inputs" );
			}

			if ( !isSimpleValue( given ) || len( given ) > 2000 ) {
				throw( type = "Templates.InvalidInput", message = "Each input is text of 2000 characters or fewer.", extendedInfo = "inputs" );
			}

			values[ name ] = toString( trim( given ) );
		}

		return values;
	}

	/** 2026-12-16 -> 16 December 2026 */
	private string function longDate( required string isoDay ){
		var parts = listToArray( arguments.isoDay, "-" );

		if ( parts.len() != 3 ) {
			return arguments.isoDay;
		}

		var months = [ "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" ];

		return int( parts[ 3 ] ) & " " & months[ int( parts[ 2 ] ) ] & " " & parts[ 1 ];
	}

}
