/**
 * LegalCMS Matters Module (plan module B04)
 *
 * Matters: opened from an accepted enquiry, with their clients, participants,
 * team, status and stage, parent and related matters, reporting groups,
 * custom fields, a timeline, and ethical walls.
 *
 * Depends on Core, on Setup (numbering, practice areas, matter types) and
 * on Clients (enquiries, contacts and clients).
 */
component {

	this.title       = "LegalCMS Matters";
	this.author      = "LegalCMS";
	this.description = "Matters, their people and links, custom fields, timeline and ethical walls.";
	this.version     = "0.1.0";

	this.cfmapping      = "matters";
	this.modelNamespace = "matters";
	this.autoMapModels  = true;

	this.entryPoint        = "";
	this.inheritEntryPoint = false;

	this.dependencies = [ "core", "setup", "clients" ];

	function configure(){
	}

	function onLoad(){
		wirebox
			.getInstance( "ApiRouteRegistry@core" )
			.resource(
				name          = "matters",
				module        = "matters",
				handler       = "MattersApi",
				only          = "index,show,create,update",
				memberActions = "restrict,unrestrict"
			)
			.resource( name = "matter-clients", module = "matters", handler = "MatterClientsApi", only = "create,remove" )
			.resource( name = "matter-participants", module = "matters", handler = "MatterParticipantsApi", only = "create,remove" )
			.resource( name = "matter-team-members", module = "matters", handler = "MatterTeamMembersApi", only = "create,update,remove" )
			.resource( name = "matter-relationships", module = "matters", handler = "MatterRelationshipsApi", only = "create,remove" )
			.resource( name = "matter-events", module = "matters", handler = "MatterEventsApi", only = "index,create" )
			.resource( name = "matter-access", module = "matters", handler = "MatterAccessApi", only = "index,create,remove" )
			.resource( name = "matter-stages", module = "matters", handler = "MatterStagesApi" )
			.resource( name = "matter-groups", module = "matters", handler = "MatterGroupsApi" )
			.resource( name = "matter-custom-fields", module = "matters", handler = "MatterCustomFieldsApi" );

		// Staff open and work on matters. Walls (matters.walls) stay with the
		// owner, who can grant them.
		wirebox
			.getInstance( "RoleService@core" )
			.extendDefaultRole( "staff", [ "matters.view", "matters.manage" ] );
	}

}
