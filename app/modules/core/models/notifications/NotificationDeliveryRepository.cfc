/**
 * One row per reminder per person per channel. The unique key is what makes
 * "sent once" hold when the run repeats, overlaps itself or runs on two
 * servers: a row is claimed by moving it to `sending` in one conditional
 * UPDATE, and only the run whose UPDATE changed it sends.
 *
 * Every query names the firm. The scheduled run has no request, so there is
 * no TenantContext to read it from.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	variables.TABLE = "notification_deliveries";

	/** Tries after which a failed delivery is left alone. */
	variables.MAX_ATTEMPTS = 5;

	/** A claim older than this was a run that died mid-send; it may be claimed again. */
	variables.STALE_CLAIM_MINUTES = 60;

	/** Add the row unless it is there already. */
	function ensure( required numeric firmId, required numeric userId, required string channel, required string key, required string source ){
		var stamp = { value : now(), cfsqltype : "cf_sql_timestamp" };

		queryExecute(
			"INSERT IGNORE INTO notification_deliveries
			 ( firm_id, user_id, channel, dedupe_key, source, status, attempts, created_at, updated_at )
			 VALUES ( :firmId, :userId, :channel, :dedupeKey, :source, 'pending', 0, :stamp, :stamp )",
			{
				firmId    : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				userId    : { value : arguments.userId, cfsqltype : "cf_sql_bigint" },
				channel   : { value : arguments.channel, cfsqltype : "cf_sql_varchar" },
				dedupeKey : { value : arguments.key, cfsqltype : "cf_sql_varchar" },
				source    : { value : arguments.source, cfsqltype : "cf_sql_varchar" },
				stamp     : stamp
			}
		);

		return this;
	}

	/**
	 * Claim the person's deliveries with these keys that still need sending:
	 * pending, failed with tries left, or claimed by a run that never finished.
	 *
	 * @return the ids claimed by this call, with their keys: `{ id : key }`
	 */
	struct function claim( required numeric firmId, required numeric userId, required string channel, required array keys ){
		var claimed = {};

		if ( arguments.keys.isEmpty() ) {
			return claimed;
		}

		var stale = { value : dateAdd( "n", -variables.STALE_CLAIM_MINUTES, now() ), cfsqltype : "cf_sql_timestamp" };
		var found = queryExecute(
			"SELECT id, dedupe_key FROM notification_deliveries
			 WHERE firm_id = :firmId AND user_id = :userId AND channel = :channel AND dedupe_key IN ( :keys )
			   AND ( status = 'pending'
			         OR ( status = 'failed' AND attempts < :maxTries )
			         OR ( status = 'sending' AND claimed_at < :stale ) )",
			{
				firmId   : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				userId   : { value : arguments.userId, cfsqltype : "cf_sql_bigint" },
				channel  : { value : arguments.channel, cfsqltype : "cf_sql_varchar" },
				keys     : { value : arguments.keys.toList(), cfsqltype : "cf_sql_varchar", list : true },
				maxTries : { value : variables.MAX_ATTEMPTS, cfsqltype : "cf_sql_integer" },
				stale    : stale
			},
			{ returntype : "array" }
		);

		for ( var row in found ) {
			var stamp = { value : now(), cfsqltype : "cf_sql_timestamp" };

			// The same test again in the UPDATE, so of two runs only one moves it.
			var outcome = variables.query
				.from( variables.TABLE )
				.where( "id", row.id )
				.where( "firm_id", arguments.firmId )
				.where( ( q ) => q
					.where( "status", "pending" )
					.orWhere( ( failed ) => failed.where( "status", "failed" ).where( "attempts", "<", variables.MAX_ATTEMPTS ) )
					.orWhere( ( abandoned ) => abandoned.where( "status", "sending" ).where( "claimed_at", "<", stale ) )
				)
				.update( { "status" : "sending", "claimed_at" : stamp, "updated_at" : stamp } );

			if ( affectedRows( outcome ) == 1 ) {
				claimed[ toString( row.id ) ] = row.dedupe_key;
			}
		}

		return claimed;
	}

	function markSent( required numeric firmId, required array ids ){
		if ( arguments.ids.isEmpty() ) {
			return this;
		}

		queryExecute(
			"UPDATE notification_deliveries
			 SET status = 'sent', sent_at = :stamp, attempts = attempts + 1, last_error = NULL, updated_at = :stamp
			 WHERE firm_id = :firmId AND id IN ( :ids ) AND status = 'sending'",
			{
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				ids    : { value : arguments.ids.toList(), cfsqltype : "cf_sql_bigint", list : true },
				stamp  : { value : now(), cfsqltype : "cf_sql_timestamp" }
			}
		);

		return this;
	}

	function markFailed( required numeric firmId, required array ids, required string error ){
		if ( arguments.ids.isEmpty() ) {
			return this;
		}

		queryExecute(
			"UPDATE notification_deliveries
			 SET status = 'failed', attempts = attempts + 1, last_error = :error, claimed_at = NULL, updated_at = :stamp
			 WHERE firm_id = :firmId AND id IN ( :ids ) AND status = 'sending'",
			{
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				ids    : { value : arguments.ids.toList(), cfsqltype : "cf_sql_bigint", list : true },
				error  : { value : left( arguments.error, 500 ), cfsqltype : "cf_sql_varchar" },
				stamp  : { value : now(), cfsqltype : "cf_sql_timestamp" }
			}
		);

		return this;
	}

}
