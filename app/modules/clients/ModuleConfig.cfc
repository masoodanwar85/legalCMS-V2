/**
 * LegalCMS Clients Module (plan modules A04 and A05)
 *
 * Contacts (every person and organisation the firm deals with) and clients
 * (the contacts it acts for). Intake and the conflict check arrive here in the
 * next group, which is why the module is called `clients` rather than
 * `contacts`.
 *
 * Depends on Core and on Setup, which issues client numbers.
 */
component {

	this.title       = "LegalCMS Clients";
	this.author      = "LegalCMS";
	this.description = "Contacts, their details and relationships, and clients.";
	this.version     = "0.1.0";

	this.cfmapping      = "clients";
	this.modelNamespace = "clients";
	this.autoMapModels  = true;

	this.entryPoint        = "";
	this.inheritEntryPoint = false;

	this.dependencies = [ "core", "setup" ];

	function configure(){
	}

	function onLoad(){
		wirebox
			.getInstance( "ApiRouteRegistry@core" )
			.resource( name = "contacts", module = "clients", handler = "ContactsApi" )
			.resource(
				name    = "contact-relationships",
				module  = "clients",
				handler = "ContactRelationshipsApi",
				only    = "index,show,create,remove"
			)
			.resource( name = "clients", module = "clients", handler = "ClientsApi", only = "index,show,create,update" );

		// Staff do the day-to-day work: they add contacts and open clients.
		// Deleting a contact (contacts.delete) stays with the owner.
		wirebox
			.getInstance( "RoleService@core" )
			.extendDefaultRole( "staff", [ "contacts.view", "contacts.manage", "clients.view", "clients.manage" ] );
	}

}
