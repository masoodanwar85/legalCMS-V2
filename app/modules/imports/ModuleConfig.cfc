/**
 * LegalCMS Imports Module
 *
 * A new firm's existing contacts, clients and open matters, loaded from an
 * Excel template instead of retyped: upload, preview, decide, import, undo.
 *
 * On top of everything it writes to, and nothing depends on it. The records
 * are made by the services that own them (ContactService, ClientService,
 * MatterService), so their rules apply here too.
 */
component {

	this.title       = "LegalCMS Imports";
	this.author      = "LegalCMS";
	this.description = "Loads a firm's existing contacts, clients and open matters from a spreadsheet.";
	this.version     = "0.1.0";

	this.cfmapping      = "imports";
	this.modelNamespace = "imports";
	this.autoMapModels  = true;

	this.entryPoint        = "";
	this.inheritEntryPoint = false;

	this.dependencies = [ "core", "setup", "clients", "matters", "documents" ];

	function configure(){
	}

	// No `extendDefaultRole`: importing opens matters with no conflict check
	// recorded, so only the owner role has it unless the owner grants it.
	function onLoad(){
		// A preview is its uploader's alone, and may name matters about to be restricted.
		wirebox.getInstance( "FirmExportRegistry@core" ).registerPrivateColumns( "data_imports", [ "rows_json", "decisions_json" ] );

		wirebox
			.getInstance( "ApiRouteRegistry@core" )
			.resource(
				name          = "data-imports",
				module        = "imports",
				handler       = "DataImportsApi",
				only          = "index,show,create,remove",
				memberActions = "decide,run,undo"
			)
			.resource(
				name     = "data-import-template",
				module   = "imports",
				handler  = "DataImportTemplateApi",
				only     = "show",
				singular = true
			);
	}

}
