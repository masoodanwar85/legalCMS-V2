/**
 * Where feature modules tell a firm export which stored files to include.
 * Core finds every table with a `firm_id` by itself, but it cannot know
 * where a module keeps files without depending on it, so a module registers
 * from its own `onLoad`:
 *
 *     wirebox.getInstance( "FirmExportRegistry@core" ).registerFiles( "documents", ( firmId ) => [
 *         { path : "/abs/path/to/file", entry : "firm/7/2026/12/ab12.pdf" }
 *     ] );
 *
 * A provider returns the firm's files only; `entry` is the path inside the
 * ZIP, under `files/<name>/`.
 *
 * A module whose rules hide records from some people (matters' ethical
 * walls) registers a guard: given `( firmId, userId )` it returns "" or why
 * that person may not export the whole firm.
 *
 * A module that keeps something private even from an exporter (an import's
 * unfinished preview) names those columns, and they are left out.
 */
component singleton {

	variables.providers = {};
	variables.guards    = {};
	variables.private   = {};

	function registerFiles( required string name, required any provider ){
		variables.providers[ arguments.name ] = arguments.provider;

		return this;
	}

	struct function getFileProviders(){
		return variables.providers;
	}

	/** @columns names in `table` that no export may hold */
	function registerPrivateColumns( required string table, required array columns ){
		variables.private[ arguments.table ] = arguments.columns;

		return this;
	}

	boolean function isPrivate( required string table, required string column ){
		return structKeyExists( variables.private, arguments.table ) && variables.private[ arguments.table ].findNoCase( arguments.column ) > 0;
	}

	function registerGuard( required string name, required any guard ){
		variables.guards[ arguments.name ] = arguments.guard;

		return this;
	}

	/** @return the first reason a guard gives, or "". */
	string function refusalFor( required numeric firmId, required numeric userId ){
		for ( var name in variables.guards ) {
			var guard  = variables.guards[ name ];
			var reason = guard( arguments.firmId, arguments.userId );

			if ( len( reason ) ) {
				return reason;
			}
		}

		return "";
	}

}
