/**
 * LegalCMS Matters Module (plan modules B03, B04, B12 and part of D04)
 *
 * Matters: opened from an accepted enquiry, with their clients, participants,
 * team, status and stage, parent and related matters, reporting groups,
 * custom fields, a timeline, and ethical walls. What the firm was engaged to
 * do and what clients instructed. Closing a matter, with checks from the
 * modules that depend on this one (ClosureCheckRegistry), and reopening it.
 * How long closed files are kept, and legal holds.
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
		// A firm export holds every matter, so it must not get round a wall.
		var walls = wirebox.getInstance( "MatterAccessService@matters" );

		wirebox
			.getInstance( "FirmExportRegistry@core" )
			.registerGuard( "matters", ( firmId, userId ) => walls.countHiddenFrom( firmId, userId ) > 0
				? "An ethical wall keeps you out of at least one matter, so you cannot export the whole firm."
				: "" );

		// Nor may the change log, which holds copies of what the wall hides.
		wirebox
			.getInstance( "ChangeLogAccess@core" )
			.registerOpen( [ "matter_stage", "matter_group", "matter_custom_field", "retention_rule" ] )
			.registerMatterTypes( [ "matter_client", "matter_participant", "matter_team_member", "matter_note", "legal_hold", "instruction" ] )
			.registerHidden( ( firmId, userId ) => walls.listHiddenFrom( firmId, userId ) );

		wirebox
			.getInstance( "ContactMergeRegistry@clients" )
			.pointsAtContact( table = "matter_participants", column = "contact_id", onceIn = [ "matter_id" ] )
			.pointsAtClient( table = "matter_clients", column = "client_id", onceIn = [ "matter_id" ] )
			.pointsAtClient( table = "engagement_acceptances", column = "client_id", onceIn = [ "engagement_id" ] )
			.pointsAtClient( table = "instructions", column = "client_id" )
			// Our client and, say, the other party on one matter are two people.
			.neverBoth(
				"SELECT 1 FROM matter_clients mc
				 JOIN clients c ON c.id = mc.client_id AND c.firm_id = mc.firm_id
				 JOIN matter_participants mp ON mp.matter_id = mc.matter_id AND mp.firm_id = mc.firm_id
				 WHERE mc.firm_id = :firmId AND c.contact_id = :oneId AND mp.contact_id = :otherId"
			);

		wirebox
			.getInstance( "ApiRouteRegistry@core" )
			.resource(
				name          = "matters",
				module        = "matters",
				handler       = "MattersApi",
				only          = "index,show,create,update",
				memberActions = "restrict,unrestrict,reopen"
			)
			.resource( name = "matter-clients", module = "matters", handler = "MatterClientsApi", only = "create,remove" )
			.resource( name = "matter-participants", module = "matters", handler = "MatterParticipantsApi", only = "create,remove" )
			.resource( name = "matter-team-members", module = "matters", handler = "MatterTeamMembersApi", only = "create,update,remove" )
			.resource( name = "matter-relationships", module = "matters", handler = "MatterRelationshipsApi", only = "create,remove" )
			.resource( name = "matter-events", module = "matters", handler = "MatterEventsApi", only = "index,create" )
			.resource( name = "matter-access", module = "matters", handler = "MatterAccessApi", only = "index,create,remove" )
			.resource(
				name          = "engagements",
				module        = "matters",
				handler       = "EngagementsApi",
				only          = "index,show,create,update",
				memberActions = "accept,finish"
			)
			.resource( name = "instructions", module = "matters", handler = "InstructionsApi", only = "index,create" )
			.resource(
				name          = "matter-closures",
				module        = "matters",
				handler       = "MatterClosuresApi",
				only          = "index,create",
				memberActions = "recheck,explain,cancel,close"
			)
			.resource( name = "matter-records", module = "matters", handler = "MatterRecordsApi", only = "index,show" )
			.resource( name = "legal-holds", module = "matters", handler = "LegalHoldsApi", only = "create", memberActions = "release" )
			.resource( name = "retention-rules", module = "matters", handler = "RetentionRulesApi" )
			.resource( name = "matter-stages", module = "matters", handler = "MatterStagesApi" )
			.resource( name = "matter-groups", module = "matters", handler = "MatterGroupsApi" )
			.resource( name = "matter-custom-fields", module = "matters", handler = "MatterCustomFieldsApi" );

		// Staff open and work on matters, and prepare a closing. Closing
		// (matters.close), releasing legal holds (matters.holds) and walls
		// (matters.walls) stay with the owner, who can grant them.
		wirebox
			.getInstance( "RoleService@core" )
			.extendDefaultRole( "staff", [ "matters.view", "matters.manage" ] );
	}

}
