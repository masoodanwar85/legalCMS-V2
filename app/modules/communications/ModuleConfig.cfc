/**
 * LegalCMS Communications Module (plan module B10)
 *
 * What was said on a matter: emails saved from a file with their
 * attachments, phone calls, and file notes. Entries are never edited or
 * deleted: a typed one is corrected by a new one, and one on the wrong matter
 * is withdrawn.
 *
 * Depends on Core, on Clients (its value reader and contacts' emails), on
 * Matters (the matter, its walls, holds and timeline) and on Documents (file
 * storage, the malware scan, and saving an attachment as a document).
 */
component {

	this.title       = "LegalCMS Communications";
	this.author      = "LegalCMS";
	this.description = "Emails, phone calls and file notes on a matter.";
	this.version     = "0.1.0";

	this.cfmapping      = "communications";
	this.modelNamespace = "communications";
	this.autoMapModels  = true;

	this.entryPoint        = "";
	this.inheritEntryPoint = false;

	this.dependencies = [ "core", "clients", "matters", "documents" ];

	function configure(){
	}

	function onLoad(){
		wirebox
			.getInstance( "ChangeLogAccess@core" )
			.registerMatterTypes( [ "communication" ] );

		wirebox
			.getInstance( "ContactMergeRegistry@clients" )
			.pointsAtContact( table = "communication_participants", column = "contact_id" );

		wirebox
			.getInstance( "ApiRouteRegistry@core" )
			.resource(
				name          = "communications",
				module        = "communications",
				handler       = "CommunicationsApi",
				only          = "index,show,create",
				memberActions = "withdraw,attach"
			)
			.resource( name = "communication-emails", module = "communications", handler = "CommunicationEmailsApi", only = "create" )
			.resource(
				name          = "communication-files",
				module        = "communications",
				handler       = "CommunicationFilesApi",
				only          = "show",
				memberActions = "document:saveAsDocument"
			);

		// Withdrawing what someone else recorded stays with the owner, who can grant it.
		wirebox
			.getInstance( "RoleService@core" )
			.extendDefaultRole( "staff", [ "communications.view", "communications.manage" ] );
	}

}
