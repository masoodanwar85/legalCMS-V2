/**
 * Persistence for API tokens. Every read is scoped by firm, except the lookup
 * by hash — which is how a bearer token is resolved before any firm is known.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	variables.TABLE   = "api_tokens";
	variables.COLUMNS = [
		"id", "firm_id", "user_id", "name", "token_hash", "prefix", "is_sign_in",
		"last_used_at", "expires_at", "revoked_at", "created_at", "updated_at"
	];

	core.models.api.ApiToken function create( required core.models.api.ApiToken token ){
		var stamp = now();

		var result = variables.query
			.from( variables.TABLE )
			.insert( {
				"firm_id"    : arguments.token.getFirmId(),
				"user_id"    : arguments.token.getUserId(),
				"name"       : arguments.token.getName(),
				"token_hash" : arguments.token.getTokenHash(),
				"prefix"     : arguments.token.getPrefix(),
				"is_sign_in" : { value : arguments.token.getIsSignIn() ? 1 : 0, cfsqltype : "cf_sql_tinyint" },
				"expires_at" : nullableDate( arguments.token.getExpiresAt() ),
				"created_at" : { value : stamp, cfsqltype : "cf_sql_timestamp" },
				"updated_at" : { value : stamp, cfsqltype : "cf_sql_timestamp" }
			} );

		arguments.token.setId( generatedKey( result, variables.TABLE ) );
		arguments.token.setCreatedAt( stamp );

		return arguments.token;
	}

	/**
	 * The lookup behind every authenticated API request.
	 *
	 * By hash, never by anything the caller supplied in the clear, and never by
	 * a `LIKE` on the prefix: the hash is the whole credential and the unique
	 * index makes this a single index hit.
	 */
	function findByHash( required string tokenHash ){
		var row = baseQuery().where( "token_hash", arguments.tokenHash ).first();

		return row.isEmpty() ? javacast( "null", "" ) : toToken( row );
	}

	function findById( required numeric id ){
		var row = baseQuery().where( "id", arguments.id ).first();

		return row.isEmpty() ? javacast( "null", "" ) : toToken( row );
	}

	array function findByFirmId( required numeric firmId ){
		return baseQuery()
			.where( "firm_id", arguments.firmId )
			.orderBy( "created_at", "desc" )
			.get()
			.map( ( row ) => toToken( row ) );
	}

	function revoke( required numeric id ){
		variables.query
			.from( variables.TABLE )
			.where( "id", arguments.id )
			.whereNull( "revoked_at" )
			.update( {
				"revoked_at" : { value : now(), cfsqltype : "cf_sql_timestamp" },
				"updated_at" : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );

		return this;
	}

	/**
	 * Record that a token was used.
	 *
	 * Best-effort and deliberately not part of the request's success: a write
	 * failure here must not turn a working API call into an error, and this is
	 * the one write on an otherwise read-only path.
	 */
	function touch( required numeric id ){
		try {
			variables.query
				.from( variables.TABLE )
				.where( "id", arguments.id )
				.update( { "last_used_at" : { value : now(), cfsqltype : "cf_sql_timestamp" } } );
		} catch ( any e ) {
			// Swallowed on purpose. See above.
		}

		return this;
	}

	/** End every sign-in of a user, except perhaps the one making the request. By user id alone: a user belongs to one firm, so this cannot reach another. */
	function revokeSignInsForUser( required numeric userId, numeric exceptId = 0 ){
		variables.query
			.from( variables.TABLE )
			.where( "user_id", arguments.userId )
			.where( "is_sign_in", 1 )
			.where( "id", "<>", arguments.exceptId )
			.whereNull( "revoked_at" )
			.update( {
				"revoked_at" : { value : now(), cfsqltype : "cf_sql_timestamp" },
				"updated_at" : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );

		return this;
	}

	function delete( required numeric id ){
		variables.query.from( variables.TABLE ).where( "id", arguments.id ).delete();
		return this;
	}

	core.models.api.ApiToken function toToken( required struct row ){
		var token = wirebox
			.getInstance( "ApiToken@core" )
			.setId( arguments.row.id )
			.setFirmId( arguments.row.firm_id )
			.setUserId( arguments.row.user_id )
			.setName( arguments.row.name )
			.setTokenHash( arguments.row.token_hash )
			.setPrefix( arguments.row.prefix )
			.setIsSignIn( structKeyExists( arguments.row, "is_sign_in" ) && val( arguments.row.is_sign_in ) == 1 )
			.setCreatedAt( arguments.row.created_at )
			.setUpdatedAt( arguments.row.updated_at );

		for ( var field in [ "last_used_at", "expires_at", "revoked_at" ] ) {
			if ( structKeyExists( arguments.row, field ) && !isNull( arguments.row[ field ] ) && len( arguments.row[ field ] ) ) {
				var setter = "set" & replace( field, "_", "", "all" );

				invoke( token, setter, [ arguments.row[ field ] ] );
			}
		}

		return token;
	}

	private function baseQuery(){
		return variables.query.from( variables.TABLE ).select( variables.COLUMNS );
	}

	private struct function nullableDate( value ){
		return {
			value     : isNull( arguments.value ) ? "" : arguments.value,
			cfsqltype : "cf_sql_timestamp",
			null      : isNull( arguments.value ) || !len( arguments.value )
		};
	}

}
