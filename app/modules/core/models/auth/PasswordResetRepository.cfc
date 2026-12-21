/**
 * Persistence for "forgot password" links. Every read and write is scoped to
 * the current firm.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	property name="tenantContext" inject="TenantContext@core";

	variables.TABLE = "password_resets";

	function create( required numeric userId, required string tokenHash, required date expiresAt ){
		variables.query
			.from( variables.TABLE )
			.insert( {
				"firm_id"    : tenantContext.getCurrentTenantId(),
				"user_id"    : arguments.userId,
				"token_hash" : arguments.tokenHash,
				"expires_at" : { value : arguments.expiresAt, cfsqltype : "cf_sql_timestamp" },
				"created_at" : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );

		return this;
	}

	numeric function countSince( required numeric userId, required date since ){
		return variables.query
			.from( variables.TABLE )
			.where( "firm_id", tenantContext.getCurrentTenantId() )
			.where( "user_id", arguments.userId )
			.where( "created_at", ">=", { value : arguments.since, cfsqltype : "cf_sql_timestamp" } )
			.count();
	}

	/** @return { id, user_id } of a live link, or an empty struct. */
	struct function findLive( required string tokenHash ){
		return variables.query
			.from( variables.TABLE )
			.select( [ "id", "user_id" ] )
			.where( "firm_id", tenantContext.getCurrentTenantId() )
			.where( "token_hash", arguments.tokenHash )
			.whereNull( "used_at" )
			.where( "expires_at", ">", { value : now(), cfsqltype : "cf_sql_timestamp" } )
			.first();
	}

	/**
	 * Spend every open link of the user, the one being used included, so an
	 * older email cannot be used afterwards.
	 *
	 * @return false when the link given was spent by another request first.
	 */
	boolean function spend( required numeric resetId, required numeric userId ){
		var outcome = variables.query
			.from( variables.TABLE )
			.where( "firm_id", tenantContext.getCurrentTenantId() )
			.where( "id", arguments.resetId )
			.whereNull( "used_at" )
			.update( { "used_at" : { value : now(), cfsqltype : "cf_sql_timestamp" } } );

		if ( affectedRows( outcome ) != 1 ) {
			return false;
		}

		variables.query
			.from( variables.TABLE )
			.where( "firm_id", tenantContext.getCurrentTenantId() )
			.where( "user_id", arguments.userId )
			.whereNull( "used_at" )
			.update( { "used_at" : { value : now(), cfsqltype : "cf_sql_timestamp" } } );

		return true;
	}

}
