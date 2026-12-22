/**
 * LegalCMS Setup Module (plan module A06)
 *
 * The firm's classification of work and its numbering: practice areas, matter
 * types and subtypes, matter and client number sequences, and the shared list
 * of Australian jurisdictions. Matters (a later group) classify and number
 * themselves from here; nothing here knows about matters.
 *
 * Depends on Core only. Everything it adds to Core (API routes, the staff
 * role's read access) goes through Core's registration calls in `onLoad`.
 */
component {

	this.title       = "LegalCMS Setup";
	this.author      = "LegalCMS";
	this.description = "Practice areas, matter types, numbering and jurisdictions.";
	this.version     = "0.1.0";

	this.cfmapping      = "setup";
	this.modelNamespace = "setup";
	this.autoMapModels  = true;

	// Routes are declared through Core's ApiRouteRegistry, under /api/v1.
	this.entryPoint        = "";
	this.inheritEntryPoint = false;

	this.dependencies = [ "core" ];

	function configure(){
	}

	function onLoad(){
		wirebox
			.getInstance( "ChangeLogAccess@core" )
			.registerOpen( [ "practice_area", "matter_type", "matter_subtype", "number_sequence" ] );

		wirebox
			.getInstance( "ApiRouteRegistry@core" )
			.resource( name = "jurisdictions", module = "setup", handler = "JurisdictionsApi", only = "index" )
			.resource( name = "practice-areas", module = "setup", handler = "PracticeAreasApi" )
			.resource( name = "matter-types", module = "setup", handler = "MatterTypesApi" )
			.resource( name = "matter-subtypes", module = "setup", handler = "MatterSubtypesApi" )
			.resource( name = "number-sequences", module = "setup", handler = "NumberSequencesApi", only = "index,show,update" );

		// Everyone in the firm can see how work is classified; only the owner
		// (who holds every permission) can change it.
		wirebox.getInstance( "RoleService@core" ).extendDefaultRole( "staff", [ "setup.view" ] );
	}

}
