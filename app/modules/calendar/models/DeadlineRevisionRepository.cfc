/**
 * Every date a deadline has had. Rows are only ever added: the first is the
 * date it was entered with, and each change adds one with its reason.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	array function forDeadline( required numeric firmId, required numeric deadlineId ){
		var found = [];

		for ( var row in queryExecute(
			"SELECT * FROM deadline_revisions WHERE firm_id = :firmId AND deadline_id = :deadlineId ORDER BY id",
			{
				firmId     : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				deadlineId : { value : arguments.deadlineId, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		) ) {
			found.append( {
				"id"              : javacast( "long", row.id ),
				"previousDueOn"   : isNull( row.previous_due_on ) || !len( row.previous_due_on ) ? "" : dateFormat( row.previous_due_on, "yyyy-mm-dd" ),
				"previousDueTime" : textOf( row, "previous_due_time" ),
				"previousTimezone": textOf( row, "previous_timezone" ),
				"previousSource"  : textOf( row, "previous_source" ),
				"newDueOn"        : dateFormat( row.new_due_on, "yyyy-mm-dd" ),
				"newDueTime"      : textOf( row, "new_due_time" ),
				"timezone"        : row.timezone,
				"reason"          : row.reason,
				"sourceReference" : textOf( row, "source_reference" ),
				"changedBy"       : row.changed_by,
				"changedAt"       : dateTimeFormat( row.created_at, "iso" )
			} );
		}

		return found;
	}

	function add(
		required numeric firmId,
		required numeric deadlineId,
		required string previousDueOn,
		required string previousDueTime,
		required string newDueOn,
		required string newDueTime,
		required string timezone,
		required string reason,
		required string sourceReference,
		required struct user,
		string previousTimezone = "",
		string previousSource = ""
	){
		variables.query
			.from( "deadline_revisions" )
			.insert( {
				"firm_id"            : arguments.firmId,
				"deadline_id"        : arguments.deadlineId,
				"previous_due_on"    : { value : arguments.previousDueOn, cfsqltype : "cf_sql_date", null : !len( arguments.previousDueOn ) },
				"previous_due_time"  : { value : arguments.previousDueTime, cfsqltype : "cf_sql_varchar", null : !len( arguments.previousDueTime ) },
				"previous_timezone"  : { value : arguments.previousTimezone, cfsqltype : "cf_sql_varchar", null : !len( arguments.previousTimezone ) },
				"previous_source"    : { value : arguments.previousSource, cfsqltype : "cf_sql_varchar", null : !len( arguments.previousSource ) },
				"new_due_on"         : { value : arguments.newDueOn, cfsqltype : "cf_sql_date" },
				"new_due_time"       : { value : arguments.newDueTime, cfsqltype : "cf_sql_varchar", null : !len( arguments.newDueTime ) },
				"timezone"           : { value : arguments.timezone, cfsqltype : "cf_sql_varchar" },
				"reason"             : { value : arguments.reason, cfsqltype : "cf_sql_varchar" },
				"source_reference"   : { value : arguments.sourceReference, cfsqltype : "cf_sql_varchar", null : !len( arguments.sourceReference ) },
				"changed_by_user_id" : { value : val( arguments.user.id ), cfsqltype : "cf_sql_bigint", null : val( arguments.user.id ) <= 0 },
				"changed_by"         : { value : left( arguments.user.name, 150 ), cfsqltype : "cf_sql_varchar" },
				"created_at"         : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );

		return this;
	}

	private string function textOf( required struct row, required string column ){
		var raw = structKeyExists( arguments.row, arguments.column ) ? arguments.row[ arguments.column ] : "";

		if ( isNull( raw ) ) {
			return "";
		}

		return raw;
	}

}
