/**
 * Timers. A fee earner has at most one running, which the database holds to
 * with a unique index on the running staff id. See TimeService.
 */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "timer_sessions";
	variables.ORDER_BY = [ "started_at" ];
	variables.FIELDS   = [
		{ column : "staff_id",      key : "staffId",     type : "id" },
		{ column : "matter_id",     key : "matterId",    type : "id" },
		{ column : "description",   key : "description", type : "string" },
		{ column : "started_at",    key : "startedAt",   type : "datetime" },
		{ column : "stopped_at",    key : "stoppedAt",   type : "datetime" },
		{ column : "time_entry_id", key : "timeEntryId", type : "id" }
	];

	/** The fee earner's running timer, or {}. */
	struct function runningFor( required numeric firmId, required numeric staffId ){
		var row = variables.query
			.from( variables.TABLE )
			.select( selectColumns() )
			.where( "firm_id", arguments.firmId )
			.where( "staff_id", arguments.staffId )
			.whereNull( "stopped_at" )
			.first();

		return row.isEmpty() ? {} : toRecord( row );
	}

	/**
	 * Stop a running timer, once. Two stops at the same moment: only the one
	 * whose update finds it still running wins.
	 *
	 * @return true when this call stopped it.
	 */
	boolean function stop( required numeric firmId, required numeric id, required date stoppedAt, required numeric timeEntryId ){
		var outcome = variables.query
			.from( variables.TABLE )
			.where( "id", arguments.id )
			.where( "firm_id", arguments.firmId )
			.whereNull( "stopped_at" )
			.update( {
				"stopped_at"    : { value : arguments.stoppedAt, cfsqltype : "cf_sql_timestamp" },
				"time_entry_id" : { value : arguments.timeEntryId, cfsqltype : "cf_sql_bigint", null : arguments.timeEntryId == 0 },
				"version"       : variables.query.raw( "`version` + 1" ),
				"updated_at"    : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );

		return affectedRows( outcome ) == 1;
	}

	/** Seconds from the timer's start to `until`, both in the server's clock. */
	numeric function secondsRun( required numeric firmId, required numeric id, required date until ){
		var found = queryExecute(
			"SELECT TIMESTAMPDIFF( SECOND, started_at, :until ) AS seconds FROM timer_sessions WHERE id = :id AND firm_id = :firmId",
			{
				until  : { value : arguments.until, cfsqltype : "cf_sql_timestamp" },
				id     : { value : arguments.id, cfsqltype : "cf_sql_bigint" },
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" }
			}
		);

		return val( found.seconds );
	}

}
