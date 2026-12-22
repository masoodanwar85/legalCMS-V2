/**
 * LegalCMS Documents Module (plan modules B08 and B09)
 *
 * Documents of a matter in private storage, with versions that are never
 * changed, a malware check on every file and approval of one exact version;
 * and document automation: templates and clauses with approved text,
 * generation from approved merge fields only, as a Word .docx with a PDF,
 * and a snapshot of every generation so it can be run again.
 *
 * Depends on Core, on Clients (its value reader) and on Matters (the
 * matter, its walls and its timeline).
 *
 * Settings, from the environment:
 *
 *   DOCUMENTS_SCAN_COMMAND     the malware scanner, e.g. /opt/homebrew/bin/clamdscan.
 *                              Empty: files are recorded `not_scanned`.
 *   DOCUMENTS_ALLOW_UNSCANNED  true lets a `not_scanned` (or failed) file be
 *                              downloaded. Defaults to true only when
 *                              ENVIRONMENT is development; anywhere else an
 *                              unscanned file stays closed until scanned.
 *                              Ignored in production, which never allows it.
 *   DOCUMENTS_MAX_UPLOAD_MB    the upload size cap, 25 by default.
 */
component {

	this.title       = "LegalCMS Documents";
	this.author      = "LegalCMS";
	this.description = "Documents, versions and approval; templates, clauses and generation.";
	this.version     = "0.1.0";

	this.cfmapping      = "documents";
	this.modelNamespace = "documents";
	this.autoMapModels  = true;

	this.entryPoint        = "";
	this.inheritEntryPoint = false;

	this.dependencies = [ "core", "clients", "matters" ];

	function configure(){
		var environment = lCase( getSystemSetting( "ENVIRONMENT", "production" ) );
		var allow       = trim( getSystemSetting( "DOCUMENTS_ALLOW_UNSCANNED", "" ) );

		// Left empty (as in .env.example), it follows the environment.
		if ( !len( allow ) ) {
			allow = environment == "development" ? "true" : "false";
		}

		// Production never serves an unscanned file, whatever the setting says.
		if ( environment == "production" ) {
			allow = "false";
		}

		var megabytes   = trim( getSystemSetting( "DOCUMENTS_MAX_UPLOAD_MB", "25" ) );

		settings = {
			// Under the `/storage` mapping: outside the webroot (`public`).
			"storageRoot"    : "/storage/documents",
			"scanCommand"    : getSystemSetting( "DOCUMENTS_SCAN_COMMAND", "" ),
			"allowUnscanned" : isBoolean( allow ) && allow,
			"maxUploadBytes" : ( isNumeric( megabytes ) && megabytes > 0 ? max( 1, int( megabytes ) ) : 25 ) * 1048576
		};
	}

	function onLoad(){
		var scanner = wirebox.getInstance( "FileScanner@documents" );

		wirebox.getInstance( "HealthRegistry@core" ).registerCheck( "malwareScanner", () => scanner.health() );

		// A firm export (Core) includes this firm's stored files.
		var documentService = wirebox.getInstance( "DocumentService@documents" );

		wirebox
			.getInstance( "FirmExportRegistry@core" )
			.registerFiles( "documents", ( firmId ) => documentService.exportableFiles( firmId ) );

		wirebox
			.getInstance( "ChangeLogAccess@core" )
			.registerOpen( [ "document_template", "clause" ] )
			.registerMatterTypes( [ "document", "generation_run" ] );

		wirebox
			.getInstance( "ApiRouteRegistry@core" )
			.resource(
				name          = "documents",
				module        = "documents",
				handler       = "DocumentsApi",
				only          = "index,show,create,update",
				memberActions = "upload,restore,approve"
			)
			.resource( name = "document-files", module = "documents", handler = "DocumentFilesApi", only = "show", memberActions = "rescan" )
			.resource( name = "file-scans", module = "documents", handler = "FileScansApi", only = "index", collectionActions = "rescan" )
			.resource( name = "engagement-documents", module = "documents", handler = "EngagementDocumentsApi", only = "index,create,remove" )
			.resource(
				name          = "document-templates",
				module        = "documents",
				handler       = "DocumentTemplatesApi",
				only          = "index,show,create,update",
				memberActions = "draft,approve,generate"
			)
			.resource(
				name          = "clauses",
				module        = "documents",
				handler       = "ClausesApi",
				only          = "index,show,create,update",
				memberActions = "draft,approve"
			)
			.resource( name = "generation-runs", module = "documents", handler = "GenerationRunsApi", only = "show", memberActions = "regenerate" );

		// Staff keep and generate documents. Approving a version, and the
		// firm's templates and clauses, stay with the owner, who can grant them.
		wirebox
			.getInstance( "RoleService@core" )
			.extendDefaultRole( "staff", [ "documents.view", "documents.manage" ] );
	}

}
