/**
 * A firm's AI providers.
 *
 * The sealed key is deliberately not one of FIELDS, so no read that builds
 * a record (a list, the change log's before and after) can carry it. It is
 * read and written only by `sealedKey()` and `storeKey()`.
 */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "ai_providers";
	variables.ORDER_BY = [ "priority", "name" ];
	variables.FIELDS   = [
		{ column : "kind", key : "kind", type : "string" },
		{ column : "name", key : "name", type : "string" },
		{ column : "is_enabled", key : "isEnabled", type : "bool" },
		{ column : "model", key : "model", type : "string" },
		{ column : "base_url", key : "baseUrl", type : "string" },
		{ column : "priority", key : "priority", type : "int" },
		{ column : "key_hint", key : "keyHint", type : "string" },
		{ column : "last_checked_at", key : "lastCheckedAt", type : "datetime" },
		{ column : "last_check_status", key : "lastCheckStatus", type : "string" },
		{ column : "last_check_message", key : "lastCheckMessage", type : "string" }
	];

	/** Switched on, in the order they are tried. */
	array function enabledInOrder( required numeric firmId ){
		return listForFirm( firmId = arguments.firmId, filters = { "is_enabled" : 1 } );
	}

	numeric function nextPriority( required numeric firmId ){
		var top = variables.query.from( variables.TABLE ).where( "firm_id", arguments.firmId ).max( "priority" );

		// No rows: qb answers null, or "" on some drivers.
		return isNull( top ) || !isNumeric( top ) ? 1 : val( top ) + 1;
	}

	/** The sealed key, or "" when none is saved. */
	string function sealedKey( required numeric firmId, required numeric id ){
		var row = variables.query
			.from( variables.TABLE )
			.select( [ "secret_encrypted" ] )
			.where( "id", arguments.id )
			.where( "firm_id", arguments.firmId )
			.first();

		if ( row.isEmpty() || !structKeyExists( row, "secret_encrypted" ) || isNull( row.secret_encrypted ) ) {
			return "";
		}

		return row.secret_encrypted;
	}

	/** Replace the key, or remove it with an empty `sealed`. Part of an edit the caller has versioned. */
	function storeKey( required numeric firmId, required numeric id, required string sealed, required string hint ){
		variables.query
			.from( variables.TABLE )
			.where( "id", arguments.id )
			.where( "firm_id", arguments.firmId )
			.update( {
				"secret_encrypted" : { value : arguments.sealed, cfsqltype : "cf_sql_longvarchar", null : !len( arguments.sealed ) },
				"key_hint"         : { value : arguments.hint, cfsqltype : "cf_sql_varchar", null : !len( arguments.hint ) }
			} );

		return this;
	}

	/**
	 * The result of the last connection test. Not a person's edit, so it
	 * does not move `version` and cannot make someone's open form stale.
	 */
	function recordCheck( required numeric firmId, required numeric id, required string status, required string message ){
		variables.query
			.from( variables.TABLE )
			.where( "id", arguments.id )
			.where( "firm_id", arguments.firmId )
			.update( {
				"last_checked_at"    : { value : now(), cfsqltype : "cf_sql_timestamp" },
				"last_check_status"  : { value : arguments.status, cfsqltype : "cf_sql_varchar" },
				"last_check_message" : { value : left( arguments.message, 255 ), cfsqltype : "cf_sql_varchar", null : !len( arguments.message ) }
			} );

		return this;
	}

}
