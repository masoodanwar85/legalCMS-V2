/**
 * Persistence for two-step sign-in: a user's secret, their recovery codes,
 * and the short-lived challenges between the password and the code.
 *
 * A user's two-step rows are reached by user id, which the service only ever
 * takes from a signed-in user, a challenge, or a user already checked to be
 * in the current firm. Challenges are firm-owned and every read of one is
 * scoped to the current firm, so a challenge issued on firm A's host is not
 * accepted on firm B's.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	property name="tenantContext" inject="TenantContext@core";

	/* ------------------------------------------------------------- secret */

	/** @return { secretEncrypted, enabledAt, lastStep } or an empty struct. */
	struct function findSecret( required numeric userId ){
		var row = variables.query
			.from( "user_two_step" )
			.select( [ "secret_encrypted", "enabled_at", "last_step" ] )
			.where( "user_id", arguments.userId )
			.first();

		if ( row.isEmpty() ) {
			return {};
		}

		return {
			"secretEncrypted" : row.secret_encrypted,
			"enabledAt"       : isDate( row.enabled_at ) ? row.enabled_at : "",
			"lastStep"        : isNumeric( row.last_step ) ? row.last_step : 0
		};
	}

	/** A new pending secret, replacing any earlier one that was never confirmed. */
	function savePendingSecret( required numeric userId, required string secretEncrypted ){
		var stamp = now();

		queryExecute(
			"
			INSERT INTO `user_two_step` ( `user_id`, `secret_encrypted`, `enabled_at`, `last_step`, `created_at`, `updated_at` )
			VALUES ( :userId, :secret, NULL, NULL, :stamp, :stamp )
			ON DUPLICATE KEY UPDATE
				`secret_encrypted` = IF( `enabled_at` IS NULL, VALUES( `secret_encrypted` ), `secret_encrypted` ),
				`updated_at`       = VALUES( `updated_at` )
			",
			{
				userId : { value : arguments.userId, cfsqltype : "cf_sql_bigint" },
				secret : { value : arguments.secretEncrypted, cfsqltype : "cf_sql_varchar" },
				stamp  : { value : stamp, cfsqltype : "cf_sql_timestamp" }
			}
		);

		return this;
	}

	/**
	 * Turn a pending secret on, recording the step its first code used.
	 *
	 * @return false when there was no pending secret (already on, or none).
	 */
	boolean function enable( required numeric userId, required numeric step ){
		var outcome = variables.query
			.from( "user_two_step" )
			.where( "user_id", arguments.userId )
			.whereNull( "enabled_at" )
			.update( {
				"enabled_at" : { value : now(), cfsqltype : "cf_sql_timestamp" },
				"last_step"  : { value : arguments.step, cfsqltype : "cf_sql_bigint" },
				"updated_at" : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );

		return affectedRows( outcome ) == 1;
	}

	/**
	 * Accept a code's step, once. The comparison and the write are one
	 * statement, so two requests with the same code cannot both pass.
	 */
	boolean function claimStep( required numeric userId, required numeric step ){
		var wanted  = arguments.step;
		var outcome = variables.query
			.from( "user_two_step" )
			.where( "user_id", arguments.userId )
			.whereNotNull( "enabled_at" )
			.where( ( q ) => {
				q.whereNull( "last_step" ).orWhere( "last_step", "<", wanted );
			} )
			.update( {
				"last_step"  : { value : arguments.step, cfsqltype : "cf_sql_bigint" },
				"updated_at" : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );

		return affectedRows( outcome ) == 1;
	}

	/** Two-step off: the secret and every recovery code go. */
	function removeAll( required numeric userId ){
		variables.query.from( "user_recovery_codes" ).where( "user_id", arguments.userId ).delete();
		variables.query.from( "user_two_step" ).where( "user_id", arguments.userId ).delete();

		return this;
	}

	/* ---------------------------------------------------- recovery codes */

	function replaceRecoveryCodes( required numeric userId, required array codeHashes ){
		var stamp = now();

		transaction {
			variables.query.from( "user_recovery_codes" ).where( "user_id", arguments.userId ).delete();

			for ( var codeHash in arguments.codeHashes ) {
				variables.query
					.from( "user_recovery_codes" )
					.insert( {
						"user_id"    : arguments.userId,
						"code_hash"  : codeHash,
						"created_at" : { value : stamp, cfsqltype : "cf_sql_timestamp" }
					} );
			}
		}

		return this;
	}

	/** Spend one recovery code. @return false when it is unknown or spent. */
	boolean function useRecoveryCode( required numeric userId, required string codeHash ){
		var outcome = variables.query
			.from( "user_recovery_codes" )
			.where( "user_id", arguments.userId )
			.where( "code_hash", arguments.codeHash )
			.whereNull( "used_at" )
			.update( { "used_at" : { value : now(), cfsqltype : "cf_sql_timestamp" } } );

		return affectedRows( outcome ) == 1;
	}

	numeric function countUnusedRecoveryCodes( required numeric userId ){
		return variables.query
			.from( "user_recovery_codes" )
			.where( "user_id", arguments.userId )
			.whereNull( "used_at" )
			.count();
	}

	/* -------------------------------------------------------- challenges */

	function createChallenge(
		required numeric userId,
		required string purpose,
		required string tokenHash,
		required date expiresAt
	){
		variables.query
			.from( "auth_challenges" )
			.insert( {
				"firm_id"    : tenantContext.getCurrentTenantId(),
				"user_id"    : arguments.userId,
				"purpose"    : arguments.purpose,
				"token_hash" : arguments.tokenHash,
				"expires_at" : { value : arguments.expiresAt, cfsqltype : "cf_sql_timestamp" },
				"created_at" : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );

		return this;
	}

	/** Wrong codes this user has given on the current firm since `since`, across every challenge. */
	numeric function failedAttemptsSince( required numeric userId, required date since ){
		var rows = queryExecute(
			"SELECT COALESCE( SUM( attempts ), 0 ) AS n FROM auth_challenges
			 WHERE firm_id = :firmId AND user_id = :userId AND created_at >= :since",
			{
				firmId : { value : tenantContext.getCurrentTenantId(), cfsqltype : "cf_sql_bigint" },
				userId : { value : arguments.userId, cfsqltype : "cf_sql_bigint" },
				since  : { value : arguments.since, cfsqltype : "cf_sql_timestamp" }
			}
		);

		return val( rows.n );
	}

	/** A live challenge on the current firm: unused, unexpired. @return struct or empty. */
	struct function findLiveChallenge( required string tokenHash ){
		var row = variables.query
			.from( "auth_challenges" )
			.select( [ "id", "user_id", "purpose", "attempts" ] )
			.where( "firm_id", tenantContext.getCurrentTenantId() )
			.where( "token_hash", arguments.tokenHash )
			.whereNull( "used_at" )
			.where( "expires_at", ">", { value : now(), cfsqltype : "cf_sql_timestamp" } )
			.first();

		return row;
	}

	/** One more wrong code; the challenge is spent once it reaches the limit. */
	function recordFailedAttempt( required numeric challengeId, required numeric limit ){
		// Plain SQL to fix the SET order: MySQL applies it left to right, so
		// `used_at` sees the count after this attempt. (qb does not keep the order.)
		queryExecute(
			"UPDATE auth_challenges
			    SET attempts = attempts + 1,
			        used_at  = IF( attempts >= :limit, NOW(), used_at )
			  WHERE firm_id = :firmId AND id = :id",
			{
				limit  : { value : arguments.limit, cfsqltype : "cf_sql_integer" },
				firmId : { value : tenantContext.getCurrentTenantId(), cfsqltype : "cf_sql_bigint" },
				id     : { value : arguments.challengeId, cfsqltype : "cf_sql_bigint" }
			}
		);

		return this;
	}

	/** Spend a challenge. @return false when another request spent it first. */
	boolean function consumeChallenge( required numeric challengeId ){
		var outcome = variables.query
			.from( "auth_challenges" )
			.where( "firm_id", tenantContext.getCurrentTenantId() )
			.where( "id", arguments.challengeId )
			.whereNull( "used_at" )
			.update( { "used_at" : { value : now(), cfsqltype : "cf_sql_timestamp" } } );

		return affectedRows( outcome ) == 1;
	}

}
