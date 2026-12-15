/**
 * A matter's timeline: what happened to it and when, and notes. Insert-only:
 * an entry is a record of the past, so it is never edited or deleted.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	function add(
		required numeric firmId,
		required numeric matterId,
		required string kind,
		required string summary,
		string body = "",
		numeric userId = 0,
		string userName = ""
	){
		variables.query
			.from( "matter_events" )
			.insert( {
				"firm_id"     : arguments.firmId,
				"matter_id"   : arguments.matterId,
				"occurred_at" : { value : now(), cfsqltype : "cf_sql_timestamp" },
				"kind"        : arguments.kind,
				"summary"     : left( arguments.summary, 500 ),
				"body"        : { value : arguments.body, cfsqltype : "cf_sql_longvarchar", null : !len( arguments.body ) },
				"user_id"     : { value : arguments.userId, cfsqltype : "cf_sql_bigint", null : arguments.userId <= 0 },
				"user_name"   : left( len( arguments.userName ) ? arguments.userName : "System", 150 )
			} );

		return this;
	}

	/** Newest first. */
	array function listFor(
		required numeric firmId,
		required numeric matterId,
		numeric limit  = 50,
		numeric offset = 0
	){
		var found = [];

		for ( var row in variables.query
			.from( "matter_events" )
			.where( "firm_id", arguments.firmId )
			.where( "matter_id", arguments.matterId )
			.orderBy( "occurred_at", "desc" )
			.orderBy( "id", "desc" )
			.limit( arguments.limit )
			.offset( arguments.offset )
			.get() ) {
			var body = structKeyExists( row, "body" ) && !isNull( row.body ) ? row.body : "";

			found.append( {
				"id"         : javacast( "long", row.id ),
				"occurredAt" : dateTimeFormat( row.occurred_at, "iso" ),
				"kind"       : row.kind,
				"summary"    : row.summary,
				"body"       : body,
				"userName"   : row.user_name
			} );
		}

		return found;
	}

	numeric function countFor( required numeric firmId, required numeric matterId ){
		return variables.query
			.from( "matter_events" )
			.where( "firm_id", arguments.firmId )
			.where( "matter_id", arguments.matterId )
			.count();
	}

}
