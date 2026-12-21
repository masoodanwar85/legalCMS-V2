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
 */
component singleton {

	variables.providers = {};

	function registerFiles( required string name, required any provider ){
		variables.providers[ arguments.name ] = arguments.provider;

		return this;
	}

	struct function getFileProviders(){
		return variables.providers;
	}

}
