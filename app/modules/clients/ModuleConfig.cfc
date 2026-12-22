/**
 * LegalCMS Clients Module (plan modules A04, A05, B01 and B02)
 *
 * Contacts (every person and organisation the firm deals with), clients
 * (the contacts it acts for), and the way in: enquiries, conflict checks,
 * verification of identity and authority to instruct.
 *
 * Depends on Core and on Setup, which issues client numbers and holds the
 * practice areas and matter types an enquiry is about.
 */
component {

	this.title       = "LegalCMS Clients";
	this.author      = "LegalCMS";
	this.description = "Contacts, clients, intake, conflict checks and verification of identity.";
	this.version     = "0.2.0";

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
			.getInstance( "ReminderRegistry@core" )
			.register( "identity", wirebox.getInstance( "IdentityReminders@clients" ), true );

		// Not enquiries, consultations or conflict checks: those can name a matter.
		wirebox
			.getInstance( "ChangeLogAccess@core" )
			.registerOpen( [ "contact", "client", "contact_relationship", "contact_authority", "contact_verification" ] );

		wirebox
			.getInstance( "ContactMergeRegistry@clients" )
			.pointsAtContact( table = "contact_relationships", column = "contact_id" )
			.pointsAtContact( table = "contact_relationships", column = "related_contact_id" )
			.pointsAtContact( table = "contact_authorities", column = "organisation_contact_id" )
			.pointsAtContact( table = "contact_authorities", column = "person_contact_id" )
			.pointsAtContact( table = "contact_verifications", column = "contact_id" )
			.pointsAtContact( table = "contact_merges", column = "kept_contact_id" )
			.pointsAtContact( table = "conflict_matches", column = "contact_id" )
			.pointsAtContact( table = "enquiry_parties", column = "contact_id" )
			.pointsAtClient( table = "enquiry_parties", column = "client_id" );

		wirebox
			.getInstance( "ApiRouteRegistry@core" )
			.resource( name = "contacts", module = "clients", handler = "ContactsApi" )
			.resource( name = "contact-merges", module = "clients", handler = "ContactMergesApi", only = "index,create" )
			.resource( name = "contact-duplicates", module = "clients", handler = "ContactDuplicatesApi", singular = true, only = "show" )
			.resource(
				name    = "contact-relationships",
				module  = "clients",
				handler = "ContactRelationshipsApi",
				only    = "index,show,create,remove"
			)
			.resource( name = "clients", module = "clients", handler = "ClientsApi", only = "index,show,create,update" )
			.resource(
				name          = "enquiries",
				module        = "clients",
				handler       = "EnquiriesApi",
				only          = "index,show,create,update",
				memberActions = "check,link,accept,decline,withdraw,convert"
			)
			.resource(
				name          = "conflict-checks",
				module        = "clients",
				handler       = "ConflictChecksApi",
				only          = "show",
				memberActions = "decide,consent"
			)
			.resource(
				name    = "consultations",
				module  = "clients",
				handler = "ConsultationsApi",
				only    = "show,create,update,remove"
			)
			.resource(
				name    = "contact-verifications",
				module  = "clients",
				handler = "ContactVerificationsApi",
				only    = "index,show,create"
			)
			.resource(
				name    = "contact-authorities",
				module  = "clients",
				handler = "ContactAuthoritiesApi",
				only    = "index,show,create,remove"
			);

		// Staff do the day-to-day work: they add contacts, open clients, take
		// enquiries, run conflict checks and record identity checks. Deleting
		// a contact (contacts.delete) and deciding a conflict check
		// (conflicts.decide) stay with the owner, who can grant them.
		wirebox
			.getInstance( "RoleService@core" )
			.extendDefaultRole(
				"staff",
				[
					"contacts.view",
					"contacts.manage",
					"clients.view",
					"clients.manage",
					"intake.view",
					"intake.manage",
					"identity.view",
					"identity.manage"
				]
			);
	}

}
