/**
 * Persistence for firm exports, and the generic reads an export is made of.
 *
 * Every method takes the firm id. Building runs in a background thread,
 * where there is no request and so no TenantContext: the service reads the
 * firm from TenantContext on the request thread and passes it down. Nothing
 * here takes a firm id from a request body.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	variables.TABLE   = "firm_exports";
	variables.COLUMNS = [
		"id", "firm_id", "requested_by", "status", "storage_key", "size_bytes", "summary",
		"error", "completed_at", "expires_at", "created_at", "updated_at"
	];

	numeric function create( required numeric firmId, required numeric userId ){
		var stamp  = now();
		var result = variables.query
			.from( variables.TABLE )
			.insert( {
				"firm_id"      : arguments.firmId,
				"requested_by" : arguments.userId,
				"status"       : "pending",
				"created_at"   : { value : stamp, cfsqltype : "cf_sql_timestamp" },
				"updated_at"   : { value : stamp, cfsqltype : "cf_sql_timestamp" }
			} );

		return generatedKey( result, variables.TABLE );
	}

	/** @return the row, or an empty struct when there is none in this firm. */
	struct function findForFirm( required numeric firmId, required numeric id ){
		return variables.query
			.from( variables.TABLE )
			.select( variables.COLUMNS )
			.where( "firm_id", arguments.firmId )
			.where( "id", arguments.id )
			.first();
	}

	array function listForFirm( required numeric firmId, numeric limit = 20 ){
		return variables.query
			.from( variables.TABLE )
			.select( variables.COLUMNS )
			.where( "firm_id", arguments.firmId )
			.orderBy( "id", "desc" )
			.limit( arguments.limit )
			.get();
	}

	/** An export still being made, touched since `since`: older ones died with their thread. */
	boolean function hasUnfinished( required numeric firmId, required date since ){
		return variables.query
			.from( variables.TABLE )
			.where( "firm_id", arguments.firmId )
			.whereIn( "status", [ "pending", "running" ] )
			.where( "updated_at", ">=", { value : arguments.since, cfsqltype : "cf_sql_timestamp" } )
			.exists();
	}

	/** Mark exports whose thread died (a restart mid-build) failed, in every firm. */
	function failStale( required date before ){
		variables.query
			.from( variables.TABLE )
			.whereIn( "status", [ "pending", "running" ] )
			.where( "updated_at", "<", { value : arguments.before, cfsqltype : "cf_sql_timestamp" } )
			.update( {
				"status"     : "failed",
				"error"      : "The export stopped before it finished. Make another.",
				"updated_at" : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );

		return this;
	}

	function setStatus( required numeric firmId, required numeric id, required string status, struct extra = {} ){
		var columns = duplicate( arguments.extra );

		columns[ "status" ]     = arguments.status;
		columns[ "updated_at" ] = { value : now(), cfsqltype : "cf_sql_timestamp" };

		variables.query
			.from( variables.TABLE )
			.where( "firm_id", arguments.firmId )
			.where( "id", arguments.id )
			.update( columns );

		return this;
	}

	/** Ready exports past their time, across every firm: the purge's own list. */
	array function findExpired(){
		return variables.query
			.from( variables.TABLE )
			.select( [ "id", "firm_id", "storage_key" ] )
			.where( "status", "ready" )
			.where( "expires_at", "<", { value : now(), cfsqltype : "cf_sql_timestamp" } )
			.get();
	}

	/* ------------------------------------------------ the generic export */

	/** Every base table with a `firm_id` column, found from the schema. */
	array function firmTables(){
		var found = queryExecute(
			"
			SELECT c.TABLE_NAME AS name
			FROM information_schema.COLUMNS c
			JOIN information_schema.TABLES t
				ON t.TABLE_SCHEMA = c.TABLE_SCHEMA AND t.TABLE_NAME = c.TABLE_NAME
			WHERE c.TABLE_SCHEMA = DATABASE()
				AND c.COLUMN_NAME = 'firm_id'
				AND t.TABLE_TYPE = 'BASE TABLE'
			ORDER BY c.TABLE_NAME
			"
		);

		return valueArray( found, "name" );
	}

	/** @return [ { name, type } ] in table order. */
	array function columnsOf( required string table ){
		var found = queryExecute(
			"
			SELECT COLUMN_NAME AS name, DATA_TYPE AS type
			FROM information_schema.COLUMNS
			WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = :t
			ORDER BY ORDINAL_POSITION
			",
			{ t : arguments.table }
		);
		var out = [];

		for ( var row in found ) {
			out.append( { "name" : row.name, "type" : lCase( row.type ) } );
		}

		return out;
	}

	/** The primary key's columns, so pages come back in a stable order. */
	array function keyOf( required string table ){
		var found = queryExecute(
			"
			SELECT COLUMN_NAME AS name
			FROM information_schema.KEY_COLUMN_USAGE
			WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = :t AND CONSTRAINT_NAME = 'PRIMARY'
			ORDER BY ORDINAL_POSITION
			",
			{ t : arguments.table }
		);

		return valueArray( found, "name" );
	}

	/**
	 * One page of a table's rows for one firm.
	 *
	 * The table and column names cannot be bound, so they are never taken
	 * from a caller: they come from `firmTables()`, `columnsOf()` and
	 * `keyOf()`, which read the schema, and each is checked against a plain
	 * identifier shape before it is quoted. The firm id is bound.
	 *
	 * @idColumn `firm_id` for a firm-owned table, `id` for `firms` itself.
	 */
	query function page(
		required string table,
		required array columns,
		required array orderBy,
		required string idColumn,
		required numeric firmId,
		required numeric limit,
		required numeric offset
	){
		var names = [];
		var order = [];

		for ( var column in arguments.columns ) {
			names.append( quoted( column ) );
		}

		for ( var key in arguments.orderBy ) {
			order.append( quoted( key ) );
		}

		names = names.toList( ", " );
		order = order.toList( ", " );

		return queryExecute(
			"SELECT #names# FROM #quoted( arguments.table )# WHERE #quoted( arguments.idColumn )# = :firmId"
				& ( len( order ) ? " ORDER BY #order#" : "" )
				& " LIMIT :lim OFFSET :off",
			{
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				lim    : { value : arguments.limit, cfsqltype : "cf_sql_integer" },
				off    : { value : arguments.offset, cfsqltype : "cf_sql_integer" }
			}
		);
	}

	private string function quoted( required string identifier ){
		if ( !reFind( "^[A-Za-z0-9_]{1,64}$", arguments.identifier ) ) {
			throw( type = "Export.InvalidIdentifier", message = "Not a plain table or column name." );
		}

		return "`" & arguments.identifier & "`";
	}

}
