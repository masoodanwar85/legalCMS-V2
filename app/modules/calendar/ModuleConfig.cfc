/**
 * LegalCMS Calendar Module (plan modules B07 and B11)
 *
 * The calendar, legal deadlines with their source, verification and
 * revisions, and court proceedings with their parties, hearings,
 * adjournments, orders and obligations, filings and service.
 *
 * Depends on Core, on Clients (parties are contacts) and on Matters (the
 * matter, its walls and its timeline). Setup comes in through Matters.
 */
component {

	this.title       = "LegalCMS Calendar";
	this.author      = "LegalCMS";
	this.description = "Calendar, legal deadlines and court proceedings.";
	this.version     = "0.1.0";

	this.cfmapping      = "calendar";
	this.modelNamespace = "calendar";
	this.autoMapModels  = true;

	this.entryPoint        = "";
	this.inheritEntryPoint = false;

	this.dependencies = [ "core", "setup", "clients", "matters" ];

	function configure(){
	}

	function onLoad(){
		wirebox.getInstance( "ClosureCheckRegistry@matters" ).register( "DeadlineClosureCheck@calendar" );
		wirebox.getInstance( "ReminderRegistry@core" ).register( "deadlines", wirebox.getInstance( "DeadlineReminders@calendar" ) );

		wirebox
			.getInstance( "ChangeLogAccess@core" )
			.registerMatterTypes( [ "deadline", "calendar_event" ] );

		wirebox
			.getInstance( "ContactMergeRegistry@clients" )
			.pointsAtContact( table = "proceeding_participants", column = "contact_id", onceIn = [ "proceeding_id", "role" ], apart = "represented_by_id" )
			.pointsAtContact( table = "proceeding_participants", column = "represented_by_id" )
			.pointsAtContact( table = "document_services", column = "served_on_id" );

		wirebox
			.getInstance( "ApiRouteRegistry@core" )
			.resource( name = "calendar", module = "calendar", handler = "CalendarApi", only = "index" )
			.resource( name = "calendar-events", module = "calendar", handler = "CalendarEventsApi", only = "show,create,update,remove" )
			.resource(
				name          = "deadlines",
				module        = "calendar",
				handler       = "DeadlinesApi",
				only          = "index,show,create,update",
				memberActions = "reschedule,verify,complete,vacate,reopen"
			)
			.resource( name = "proceedings", module = "calendar", handler = "ProceedingsApi", only = "index,show,create,update" )
			.resource( name = "matter-proceedings", module = "calendar", handler = "MatterProceedingsApi", only = "create,remove" )
			.resource( name = "proceeding-participants", module = "calendar", handler = "ProceedingParticipantsApi", only = "create,remove" )
			.resource(
				name          = "hearings",
				module        = "calendar",
				handler       = "HearingsApi",
				only          = "show,create,update",
				memberActions = "adjourn,vacate"
			)
			.resource( name = "court-orders", module = "calendar", handler = "CourtOrdersApi", only = "show,create,update,remove" )
			.resource(
				name          = "court-order-obligations",
				module        = "calendar",
				handler       = "CourtOrderObligationsApi",
				only          = "create,update,remove",
				memberActions = "verify,schedule"
			)
			.resource( name = "document-filings", module = "calendar", handler = "DocumentFilingsApi", only = "create,update,remove" )
			.resource( name = "document-services", module = "calendar", handler = "DocumentServicesApi", only = "create,update,remove" );

		// Staff keep the diary and record court work. Verifying a legal
		// deadline against its source stays with the owner, who can grant it.
		wirebox
			.getInstance( "RoleService@core" )
			.extendDefaultRole( "staff", [ "calendar.view", "calendar.manage", "proceedings.view", "proceedings.manage" ] );
	}

}
