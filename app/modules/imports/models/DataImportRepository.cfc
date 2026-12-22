/** The `data_imports` rows and the list of records each made. */
component singleton extends="core.models.persistence.BaseRepository" {

	variables.TABLE = "data_imports";

	// Everything but the rows and decisions, which are large and only the preview needs.
	variables.COLUMNS = [
		"id", "firm_id", "status", "original_name", "counts_json", "baseline_json", "error", "run_key",
		"created_by_user_id", "created_by_name", "imported_at", "undone_at", "undone_by_name", "created_at", "updated_at"
	];

	numeric function insert( required numeric firmId, required struct user, required string originalName, required string rowsJson, required string decisionsJson ){
		var stamp  = now();
		var result = variables.query
			.from( variables.TABLE )
			.insert( {
				"firm_id"            : arguments.firmId,
				"status"             : "preview",
				"original_name"      : left( arguments.originalName, 255 ),
				"rows_json"          : { value : arguments.rowsJson, cfsqltype : "cf_sql_longvarchar" },
				"decisions_json"     : { value : arguments.decisionsJson, cfsqltype : "cf_sql_longvarchar" },
				"created_by_user_id" : arguments.user.id,
				"created_by_name"    : left( arguments.user.name, 150 ),
				"created_at"         : { value : stamp, cfsqltype : "cf_sql_timestamp" },
				"updated_at"         : { value : stamp, cfsqltype : "cf_sql_timestamp" }
			} );

		return generatedKey( result, variables.TABLE );
	}

	/** @return the row, or an empty struct when this firm has none with that id */
	struct function findForFirm( required numeric firmId, required numeric id ){
		return variables.query
			.from( variables.TABLE )
			.select( variables.COLUMNS )
			.where( "firm_id", arguments.firmId )
			.where( "id", arguments.id )
			.first();
	}

	/** What was read from the file and what was decided: { rows, decisions } as JSON text. */
	struct function contentOf( required numeric firmId, required numeric id ){
		var row = variables.query
			.from( variables.TABLE )
			.select( [ "rows_json", "decisions_json" ] )
			.where( "firm_id", arguments.firmId )
			.where( "id", arguments.id )
			.first();

		return { "rows" : row.rows_json ?: "", "decisions" : row.decisions_json ?: "" };
	}

	/** Lock the row until the transaction ends. @return { status, run_key, confirmed_acting, updated_at }, or {} */
	struct function lock( required numeric firmId, required numeric id ){
		var rows = queryExecute(
			"SELECT status, COALESCE( run_key, '' ) AS run_key, confirmed_acting, updated_at FROM data_imports WHERE id = :id AND firm_id = :firmId FOR UPDATE",
			{
				id     : { value : arguments.id, cfsqltype : "cf_sql_bigint" },
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		);

		return rows.isEmpty() ? {} : rows[ 1 ];
	}

	/** Hold every other import of this firm until the transaction ends, so two cannot start at once. */
	function lockFirm( required numeric firmId ){
		queryExecute( "SELECT id FROM firms WHERE id = :firmId FOR UPDATE", { firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" } } );

		return this;
	}

	/**
	 * Make a run whose server died a preview again. Read first, without a lock:
	 * an UPDATE that has to look for its rows would wait on a run in progress.
	 */
	function releaseStale( required numeric firmId, required date before ){
		var dead = variables.query
			.from( variables.TABLE )
			.select( [ "id", "run_key" ] )
			.where( "firm_id", arguments.firmId )
			.where( "status", "running" )
			.where( "updated_at", "<", { value : arguments.before, cfsqltype : "cf_sql_timestamp" } )
			.get();

		for ( var row in dead ) {
			stopRun( arguments.firmId, row.id, row.run_key ?: "", "The last try stopped before it finished. Nothing was saved." );
		}

		return this;
	}

	/** End a run that saved nothing. Does nothing when another run has taken over since. */
	function stopRun( required numeric firmId, required numeric id, required string runKey, required string reason ){
		variables.query
			.from( variables.TABLE )
			.where( "firm_id", arguments.firmId )
			.where( "id", arguments.id )
			.where( "status", "running" )
			.where( "run_key", arguments.runKey )
			.update( {
				"status"     : "preview",
				"run_key"    : { value : "", cfsqltype : "cf_sql_varchar", null : true },
				"error"      : left( arguments.reason, 500 ),
				"updated_at" : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );

		return this;
	}

	/** Another import of this firm still being saved, started since `since`. */
	boolean function hasRunning( required numeric firmId, required date since ){
		return variables.query
			.from( variables.TABLE )
			.where( "firm_id", arguments.firmId )
			.where( "status", "running" )
			.where( "updated_at", ">=", { value : arguments.since, cfsqltype : "cf_sql_timestamp" } )
			.exists();
	}

	/** Newest first: everyone's finished imports, and this user's own unfinished ones. */
	array function listFor( required numeric firmId, required numeric userId, numeric limit = 50 ){
		return variables.query
			.from( variables.TABLE )
			.select( variables.COLUMNS )
			.where( "firm_id", arguments.firmId )
			.where( ( q ) => {
				q.whereIn( "status", [ "imported", "undone" ] ).orWhere( "created_by_user_id", userId );
			} )
			.orderBy( "id", "desc" )
			.limit( arguments.limit )
			.get();
	}

	/** This user's previews not yet imported: a new upload replaces them. */
	array function previewsOf( required numeric firmId, required numeric userId ){
		return variables.query
			.from( variables.TABLE )
			.select( [ "id" ] )
			.where( "firm_id", arguments.firmId )
			.where( "created_by_user_id", arguments.userId )
			.where( "status", "preview" )
			.orderBy( "id", "desc" )
			.get();
	}

	/** @values column -> value or qb binding */
	function change( required numeric firmId, required numeric id, required struct values ){
		var columns = duplicate( arguments.values );

		columns[ "updated_at" ] = { value : now(), cfsqltype : "cf_sql_timestamp" };

		variables.query
			.from( variables.TABLE )
			.where( "firm_id", arguments.firmId )
			.where( "id", arguments.id )
			.update( columns );

		return this;
	}

	/** Only a preview: an import that was done is history. */
	function deletePreview( required numeric firmId, required numeric id ){
		variables.query
			.from( variables.TABLE )
			.where( "firm_id", arguments.firmId )
			.where( "id", arguments.id )
			.where( "status", "preview" )
			.delete();

		return this;
	}

	function addRecord(
		required numeric firmId,
		required numeric importId,
		required string type,
		required numeric recordId,
		required numeric version,
		required numeric sourceRow
	){
		variables.query
			.from( "data_import_records" )
			.insert( {
				"firm_id"        : arguments.firmId,
				"import_id"      : arguments.importId,
				"record_type"    : arguments.type,
				"record_id"      : arguments.recordId,
				"record_version" : arguments.version,
				"source_row"     : arguments.sourceRow,
				"created_at"     : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );

		return this;
	}

}
