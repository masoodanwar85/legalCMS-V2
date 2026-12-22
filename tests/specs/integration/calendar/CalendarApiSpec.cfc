/**
 * Calendar, legal deadlines and court proceedings (plan modules B07 and
 * B11): a deadline keeps its source and every date it has had, is verified
 * by someone other than whoever set it, and is never moved by an
 * adjournment; a hearing's listing history survives an adjournment; an
 * order's obligations become deadlines only once verified; and walls and
 * firms hide all of it.
 *
 * Fixtures are invented names and `example.test` addresses.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-calendar-";

	function beforeAll(){
		super.beforeAll();
		variables.tokens          = getInstance( "ApiTokenService@core" );
		variables.firms           = getInstance( "FirmService@core" );
		variables.users           = getInstance( "UserService@core" );
		variables.roles           = getInstance( "RoleService@core" );
		variables.staffRecords    = getInstance( "StaffRepository@core" );
		variables.intakeService   = getInstance( "IntakeService@clients" );
		variables.conflictService = getInstance( "ConflictService@clients" );
		cleanup();

		variables.firm  = firms.createFirm( name = "Calendar One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Calendar Two", slug = PREFIX & "two" );
		firms.addDomain( firm.getId(), "#PREFIX#one.test", true );
		firms.addDomain( other.getId(), "#PREFIX#two.test", true );
		roles.seedDefaultRolesForFirm( firm.getId() );
		roles.seedDefaultRolesForFirm( other.getId() );

		variables.owner = users.createUser( firm.getId(), "Owner", "o@#PREFIX#one.test", "demo-password-123" );
		users.assignRole( owner.getId(), roles.getRoleBySlugForFirm( "owner", firm.getId() ).getId() );
		variables.clerk = users.createUser( firm.getId(), "Clerk", "c@#PREFIX#one.test", "demo-password-123" );
		users.assignRole( clerk.getId(), roles.getRoleBySlugForFirm( "staff", firm.getId() ).getId() );
		variables.otherOwner = users.createUser( other.getId(), "Other", "o@#PREFIX#two.test", "demo-password-123" );
		users.assignRole( otherOwner.getId(), roles.getRoleBySlugForFirm( "owner", other.getId() ).getId() );

		variables.ownerToken      = tokens.issue( firmId = firm.getId(), userId = owner.getId(), name = "Owner" ).getPlainToken();
		variables.clerkToken      = tokens.issue( firmId = firm.getId(), userId = clerk.getId(), name = "Clerk" ).getPlainToken();
		variables.otherOwnerToken = tokens.issue( firmId = other.getId(), userId = otherOwner.getId(), name = "Other" ).getPlainToken();

		variables.ownerUser = { id : owner.getId(), name : "Owner" };
		variables.lawyerA   = staffRecords.insert( firm.getId(), { firstName : "Avery", lastName : "Appear", status : "active", userId : owner.getId() } );
		variables.lawyerB   = staffRecords.insert( firm.getId(), { firstName : "Bailey", lastName : "Brief", status : "active", userId : clerk.getId() } );
		variables.outsideStaff = staffRecords.insert( other.getId(), { firstName : "Olive", lastName : "Outside", status : "active", userId : otherOwner.getId() } );

		variables.inTwoWeeks = dateFormat( dateAdd( "d", 14, now() ), "yyyy-mm-dd" );
		variables.inThreeWeeks = dateFormat( dateAdd( "d", 21, now() ), "yyyy-mm-dd" );
		variables.yesterday  = dateFormat( dateAdd( "d", -1, now() ), "yyyy-mm-dd" );
	}

	function afterAll(){
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "Calendar and court", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			describe( "deadlines", function(){

				it( "records a deadline with its source and keeps every date it has had", function(){
					var matter = openMatter( "Dee Deadline", "Deadline test" );
					var made   = call( "/api/v1/deadlines", "POST", deadlineInput( matter.id, { dueTime : "16:00", timezone : "Australia/Perth" } ), clerkToken );

					expect( made.status ).toBe( 201, serializeJSON( made.body ) );
					expect( made.body.data.verified ).toBeFalse();
					expect( made.body.data.dueTime ).toBe( "16:00" );
					expect( made.body.data.timezone ).toBe( "Australia/Perth" );
					expect( made.body.data.revisions.len() ).toBe( 1 );

					var id = made.body.data.id;

					expect( call( "/api/v1/deadlines", "POST", deadlineInput( matter.id, { sourceReference : "" } ), clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/deadlines", "POST", deadlineInput( matter.id, { timezone : "Europe/London" } ), clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/deadlines", "POST", deadlineInput( matter.id, { dueTime : "25:00" } ), clerkToken ).status ).toBe( 422 );

					// The date moves only with a reason, and the old one is kept.
					expect( call( "/api/v1/deadlines/#id#", "PATCH", { dueOn : inThreeWeeks }, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/deadlines/#id#/reschedule", "POST", { dueOn : inThreeWeeks }, clerkToken ).status ).toBe( 422 );

					var moved = call( "/api/v1/deadlines/#id#/reschedule", "POST", { dueOn : inThreeWeeks, reason : "Extended by consent orders.", sourceReference : "Consent orders, order 2" }, clerkToken );

					expect( moved.status ).toBe( 200, serializeJSON( moved.body ) );
					expect( moved.body.data.dueOn ).toBe( inThreeWeeks );
					expect( moved.body.data.originalDueOn ).toBe( inTwoWeeks );
					expect( moved.body.data.timezone ).toBe( "Australia/Perth" );
					expect( moved.body.data.revisions.len() ).toBe( 2 );
					expect( moved.body.data.revisions[ 2 ].previousDueOn ).toBe( inTwoWeeks );
					expect( moved.body.data.revisions[ 2 ].reason ).toBe( "Extended by consent orders." );
					expect( moved.body.data.revisions[ 2 ].previousSource ).toBe( "Order 3 of 12 May 2026, page 2" );

					// What is not sent stays: the 4pm and the Perth zone.
					expect( moved.body.data.dueTime ).toBe( "16:00" );

					// A zone-only change is kept with the zone it had.
					var rezoned = call( "/api/v1/deadlines/#id#/reschedule", "POST", { dueOn : inThreeWeeks, dueTime : "16:00", timezone : "Australia/Sydney", reason : "Registry is in Sydney." }, clerkToken );

					expect( rezoned.status ).toBe( 200, serializeJSON( rezoned.body ) );
					expect( rezoned.body.data.revisions[ 3 ].previousTimezone ).toBe( "Australia/Perth" );
					expect( rezoned.body.data.revisions[ 3 ].timezone ).toBe( "Australia/Sydney" );

					// The same date sent back, in another spelling, is not a change.
					expect( call( "/api/v1/deadlines/#id#", "PATCH", { dueTime : "16:00", title : "File defence (amended)" }, clerkToken ).status ).toBe( 200 );
					expect( call( "/api/v1/deadlines/#id#", "PATCH", { dueTime : "16:00xyz" }, clerkToken ).status ).toBe( 422 );
				} );

				it( "is verified only by someone else, and again after any change", function(){
					var matter = openMatter( "Vera Verify", "Verify test" );
					var mine   = call( "/api/v1/deadlines", "POST", deadlineInput( matter.id ), ownerToken ).body.data;
					var theirs = call( "/api/v1/deadlines", "POST", deadlineInput( matter.id ), clerkToken ).body.data;

					expect( call( "/api/v1/deadlines/#theirs.id#/verify", "POST", { version : theirs.version }, clerkToken ).status ).toBe( 403 );
					expect( call( "/api/v1/deadlines/#mine.id#/verify", "POST", { version : mine.version }, ownerToken ).status ).toBe( 422 );

					// The verifier says which version they checked.
					expect( call( "/api/v1/deadlines/#theirs.id#/verify", "POST", {}, ownerToken ).status ).toBe( 422 );

					var checked = call( "/api/v1/deadlines/#theirs.id#/verify", "POST", { version : theirs.version }, ownerToken );

					expect( checked.status ).toBe( 200, serializeJSON( checked.body ) );
					expect( checked.body.data.verified ).toBeTrue();
					expect( checked.body.data.verifiedBy ).toBe( "Owner" );

					var resourced = call( "/api/v1/deadlines/#theirs.id#", "PATCH", { sourceReference : "Order 4, page 3", reason : "Wrong order cited." }, clerkToken );

					expect( resourced.status ).toBe( 200, serializeJSON( resourced.body ) );
					expect( resourced.body.data.verified ).toBeFalse();
					expect( resourced.body.data.revisions.len() ).toBe( 2 );
					expect( resourced.body.data.revisions[ 2 ].previousSource ).toBe( "Order 3 of 12 May 2026, page 2" );
					expect( resourced.body.data.revisions[ 2 ].reason ).toBe( "Wrong order cited." );
					expect( call( "/api/v1/deadlines/#theirs.id#/verify", "POST", { version : checked.body.data.version }, ownerToken ).status ).toBe( 409 );

					var again = call( "/api/v1/deadlines/#theirs.id#/verify", "POST", { version : resourced.body.data.version }, ownerToken );

					expect( again.body.data.verified ).toBeTrue();
					expect( call( "/api/v1/deadlines/#theirs.id#/reschedule", "POST", { dueOn : inThreeWeeks, reason : "Typo in the first entry." }, clerkToken ).body.data.verified ).toBeFalse();
				} );

				it( "is met, vacated with a reason, or reopened", function(){
					var matter   = openMatter( "Mona Met", "Met test" );
					var deadline = call( "/api/v1/deadlines", "POST", deadlineInput( matter.id ), clerkToken ).body.data;

					expect( call( "/api/v1/deadlines/#deadline.id#/complete", "POST", {}, clerkToken ).body.data.status ).toBe( "met" );
					expect( call( "/api/v1/deadlines/#deadline.id#/reschedule", "POST", { dueOn : inThreeWeeks, reason : "Late" }, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/deadlines/#deadline.id#/reopen", "POST", {}, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/deadlines/#deadline.id#/reopen", "POST", { reason : "Marked met by mistake." }, clerkToken ).body.data.status ).toBe( "open" );
					expect( call( "/api/v1/deadlines/#deadline.id#/vacate", "POST", {}, clerkToken ).status ).toBe( 422 );

					var vacated = call( "/api/v1/deadlines/#deadline.id#/vacate", "POST", { reason : "Orders set aside." }, clerkToken ).body.data;

					expect( vacated.status ).toBe( "vacated" );
					expect( vacated.closedReason ).toBe( "Orders set aside." );
					expect( call( "/api/v1/matters/#matter.id#", "GET", {}, clerkToken ).body.data.timeline.map( ( e ) => e.summary ) ).toInclude( "Deadline vacated: File defence" );
				} );

				it( "lists what is overdue, unverified and the user's own", function(){
					var matter = openMatter( "Lou List", "List test" );
					var late   = call( "/api/v1/deadlines", "POST", deadlineInput( matter.id, { title : "Late one", dueOn : yesterday, responsibleStaffId : lawyerB.id } ), ownerToken );

					expect( late.status ).toBe( 201, serializeJSON( late.body ) );
					expect( late.body.data.dueState ).toBe( "overdue" );
					expect( late.body.data.responsibleName ).toBe( "Bailey Brief" );
					expect( call( "/api/v1/deadlines?due=overdue", "GET", {}, clerkToken ).body.data.map( ( d ) => d.id ) ).toInclude( late.body.data.id );
					expect( call( "/api/v1/deadlines?unverified=true&mine=true", "GET", {}, clerkToken ).body.data.map( ( d ) => d.id ) ).toInclude( late.body.data.id );
					expect( call( "/api/v1/deadlines?mine=true", "GET", {}, ownerToken ).body.data.map( ( d ) => d.id ) ).notToInclude( late.body.data.id );
					expect( call( "/api/v1/deadlines?due=sometime", "GET", {}, clerkToken ).status ).toBe( 422 );
				} );

			} );

			describe( "proceedings", function(){

				it( "opens a proceeding on a matter with its parties", function(){
					var matter = openMatter( "Sam Smith", "Smith v ABC" );
					var other  = openMatter( "Sam Smith", "Smith costs" );
					var made   = call( "/api/v1/proceedings", "POST", { matterId : matter.id, title : "Smith v ABC Pty Ltd", courtName : "Local Court of NSW", fileNumber : "2026/00012345" }, clerkToken );

					expect( made.status ).toBe( 201, serializeJSON( made.body ) );
					expect( made.body.data.matters.len() ).toBe( 1 );

					var proceeding = made.body.data;
					var plaintiff  = contact( "Sam", "Smith" );
					var company    = organisation( "Example Builders Pty Ltd" );
					var lawyers    = organisation( "Example Lawyers" );
					var added      = call( "/api/v1/proceeding-participants", "POST", { proceedingId : proceeding.id, contactId : plaintiff, role : "plaintiff", isOurClient : true }, clerkToken );

					expect( added.status ).toBe( 201, serializeJSON( added.body ) );
					expect( call( "/api/v1/proceeding-participants", "POST", { proceedingId : proceeding.id, contactId : company, role : "defendant", representedById : lawyers }, clerkToken ).status ).toBe( 201 );
					expect( call( "/api/v1/proceeding-participants", "POST", { proceedingId : proceeding.id, contactId : plaintiff, role : "plaintiff" }, clerkToken ).status ).toBe( 409 );
					expect( call( "/api/v1/proceeding-participants", "POST", { proceedingId : proceeding.id, contactId : plaintiff, role : "judge" }, clerkToken ).status ).toBe( 422 );

					var shown = call( "/api/v1/proceedings/#proceeding.id#", "GET", {}, clerkToken ).body.data;

					expect( shown.participants.len() ).toBe( 2 );
					expect( shown.participants[ 2 ].representedBy ).toBe( "Example Lawyers" );

					// Several matters may share it; it always keeps one.
					var linked = call( "/api/v1/matter-proceedings", "POST", { proceedingId : proceeding.id, matterId : other.id }, clerkToken );

					expect( linked.status ).toBe( 201, serializeJSON( linked.body ) );
					expect( call( "/api/v1/proceedings?matterId=#other.id#", "GET", {}, clerkToken ).body.data.map( ( p ) => p.id ) ).toInclude( proceeding.id );
					expect( call( "/api/v1/matter-proceedings/#linked.body.data.matters[ 2 ].id#", "DELETE", {}, clerkToken ).status ).toBe( 204 );
					expect( call( "/api/v1/matter-proceedings/#linked.body.data.matters[ 1 ].id#", "DELETE", {}, clerkToken ).status ).toBe( 409 );

					// A matter with deadlines in the proceeding stays linked.
					var relinked = call( "/api/v1/matter-proceedings", "POST", { proceedingId : proceeding.id, matterId : other.id }, clerkToken ).body.data;

					call( "/api/v1/deadlines", "POST", deadlineInput( other.id, { proceedingId : proceeding.id } ), clerkToken );
					expect( call( "/api/v1/matter-proceedings/#relinked.matters.filter( ( m ) => m.matterId == other.id )[ 1 ].id#", "DELETE", {}, clerkToken ).status ).toBe( 409 );
				} );

				it( "keeps the listing history on adjournment and moves no deadline", function(){
					var matter     = openMatter( "Ada Adjourn", "Adjournment test" );
					var proceeding = call( "/api/v1/proceedings", "POST", { matterId : matter.id, title : "Adjourn v Example", courtName : "District Court of NSW" }, clerkToken ).body.data;
					var hearing    = call( "/api/v1/hearings", "POST", { proceedingId : proceeding.id, kind : "directions", listedOn : inTwoWeeks, listedTime : "9:30", appearingStaffId : lawyerB.id }, clerkToken );

					expect( hearing.status ).toBe( 201, serializeJSON( hearing.body ) );
					expect( hearing.body.data.listedTime ).toBe( "09:30" );

					var deadline = call( "/api/v1/deadlines", "POST", deadlineInput( matter.id, { proceedingId : proceeding.id, dueOn : inTwoWeeks } ), clerkToken ).body.data;
					var first    = hearing.body.data;

					expect( call( "/api/v1/hearings/#first.id#", "PATCH", { listedOn : inThreeWeeks }, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/hearings/#first.id#/adjourn", "POST", { listedOn : inThreeWeeks }, clerkToken ).status ).toBe( 422 );

					var next = call( "/api/v1/hearings/#first.id#/adjourn", "POST", { listedOn : inThreeWeeks, reason : "Judge unavailable." }, clerkToken );

					expect( next.status ).toBe( 200, serializeJSON( next.body ) );
					expect( next.body.data.adjournedFromHearingId ).toBe( first.id );
					expect( next.body.data.listedTime ).toBe( "" );
					expect( next.body.data.appearingStaffId ).toBe( lawyerB.id );

					// Nobody chosen after all.
					var cleared = call( "/api/v1/hearings/#next.body.data.id#", "PATCH", { appearingStaffId : 0, version : next.body.data.version }, clerkToken );

					expect( cleared.status ).toBe( 200, serializeJSON( cleared.body ) );
					expect( cleared.body.data.appearingStaffId ).toBe( "" );

					var shown = call( "/api/v1/proceedings/#proceeding.id#", "GET", {}, clerkToken ).body.data;

					expect( shown.hearings.len() ).toBe( 2 );
					expect( shown.hearings[ 1 ].status ).toBe( "adjourned" );
					expect( shown.hearings[ 1 ].listedOn ).toBe( inTwoWeeks );
					expect( shown.hearings[ 1 ].adjournmentReason ).toBe( "Judge unavailable." );
					expect( shown.hearings[ 1 ].adjournedToId ).toBe( next.body.data.id );

					var still = call( "/api/v1/deadlines/#deadline.id#", "GET", {}, clerkToken ).body.data;

					expect( still.dueOn ).toBe( inTwoWeeks );
					expect( still.revisions.len() ).toBe( 1 );
					expect( call( "/api/v1/hearings/#first.id#/adjourn", "POST", { listedOn : inThreeWeeks, reason : "Again" }, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/hearings/#next.body.data.id#/vacate", "POST", { reason : "Settled." }, clerkToken ).body.data.status ).toBe( "vacated" );
				} );

				it( "turns a verified order obligation into a deadline", function(){
					var matter     = openMatter( "Ollie Order", "Order test" );
					var proceeding = call( "/api/v1/proceedings", "POST", { matterId : matter.id, title : "Order v Example", courtName : "Supreme Court of NSW" }, clerkToken ).body.data;
					var order      = call( "/api/v1/court-orders", "POST", { proceedingId : proceeding.id, madeOn : yesterday, summary : "Timetable orders", judicialOfficer : "Registrar Example" }, clerkToken );

					expect( order.status ).toBe( 201, serializeJSON( order.body ) );
					expect( call( "/api/v1/court-order-obligations", "POST", { courtOrderId : order.body.data.id, description : "File defence" }, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/court-order-obligations", "POST", { courtOrderId : order.body.data.id, description : "File defence", pageReference : "" }, clerkToken ).status ).toBe( 422 );

					var duty = call( "/api/v1/court-order-obligations", "POST", { courtOrderId : order.body.data.id, description : "Defendant to file and serve its defence", pageReference : "Order 2, page 1", obligedParty : "other_side", dueOn : inTwoWeeks, dueTime : "16:00" }, clerkToken );

					expect( duty.status ).toBe( 201, serializeJSON( duty.body ) );
					expect( call( "/api/v1/court-order-obligations/#duty.body.data.id#/schedule", "POST", { version : duty.body.data.version }, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/court-order-obligations/#duty.body.data.id#/verify", "POST", { version : duty.body.data.version }, clerkToken ).status ).toBe( 403 );
					expect( call( "/api/v1/court-order-obligations/#duty.body.data.id#/verify", "POST", {}, ownerToken ).status ).toBe( 422 );

					var verified = call( "/api/v1/court-order-obligations/#duty.body.data.id#/verify", "POST", { version : duty.body.data.version }, ownerToken );

					expect( verified.status ).toBe( 200, serializeJSON( verified.body ) );

					// Changing what the order says clears the check, until a deadline exists.
					var fixed = call( "/api/v1/court-orders/#order.body.data.id#", "PATCH", { sourceReference : "Sealed orders, 3 pages" }, clerkToken );

					expect( fixed.status ).toBe( 200, serializeJSON( fixed.body ) );
					expect( fixed.body.data.obligations[ 1 ].verifiedAt ).toBe( "" );

					verified = call( "/api/v1/court-order-obligations/#duty.body.data.id#/verify", "POST", { version : fixed.body.data.obligations[ 1 ].version }, ownerToken );
					expect( verified.status ).toBe( 200, serializeJSON( verified.body ) );

					var scheduled = call( "/api/v1/court-order-obligations/#duty.body.data.id#/schedule", "POST", { version : verified.body.data.version }, clerkToken );

					expect( scheduled.status ).toBe( 200, serializeJSON( scheduled.body ) );
					expect( scheduled.body.data.deadlineId ).notToBe( "" );

					var deadline = call( "/api/v1/deadlines/#scheduled.body.data.deadlineId#", "GET", {}, clerkToken ).body.data;

					expect( deadline.sourceType ).toBe( "court_order" );
					expect( deadline.sourceReference ).toInclude( "Order 2, page 1" );
					expect( deadline.proceedingId ).toBe( proceeding.id );
					expect( deadline.dueTime ).toBe( "16:00" );
					expect( deadline.verified ).toBeTrue();
					expect( call( "/api/v1/court-order-obligations/#duty.body.data.id#", "PATCH", { dueOn : inThreeWeeks }, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/court-orders/#order.body.data.id#", "DELETE", {}, clerkToken ).status ).toBe( 409 );
					expect( call( "/api/v1/court-orders/#order.body.data.id#", "PATCH", { madeOn : inTwoWeeks }, clerkToken ).status ).toBe( 409 );
					expect( call( "/api/v1/court-orders/#order.body.data.id#", "PATCH", { summary : "Timetable orders (amended title)" }, clerkToken ).status ).toBe( 200 );
				} );

				it( "keeps filing and service apart", function(){
					var matter     = openMatter( "Fay Filing", "Filing test" );
					var proceeding = call( "/api/v1/proceedings", "POST", { matterId : matter.id, title : "Filing v Example", courtName : "Local Court of NSW" }, clerkToken ).body.data;
					var another    = call( "/api/v1/proceedings", "POST", { matterId : matter.id, title : "Second v Example", courtName : "Local Court of NSW" }, clerkToken ).body.data;
					var filing     = call( "/api/v1/document-filings", "POST", { proceedingId : proceeding.id, documentTitle : "Statement of claim", status : "lodged", lodgedOn : yesterday }, clerkToken );
					var foreign    = call( "/api/v1/document-filings", "POST", { proceedingId : another.id, documentTitle : "Other claim" }, clerkToken ).body.data;
					var served     = contact( "Seth", "Served" );

					expect( filing.status ).toBe( 201, serializeJSON( filing.body ) );
					expect( call( "/api/v1/document-filings/#filing.body.data.id#", "PATCH", { status : "accepted", acceptedOn : yesterday }, clerkToken ).body.data.status ).toBe( "accepted" );

					var service = call( "/api/v1/document-services", "POST", { proceedingId : proceeding.id, filingId : filing.body.data.id, documentTitle : "Sealed statement of claim", serviceMethod : "personal", servedOn : yesterday, servedOnId : served }, clerkToken );

					expect( service.status ).toBe( 201, serializeJSON( service.body ) );
					expect( service.body.data.servedOnName ).toBe( "Seth Served" );
					expect( call( "/api/v1/document-services", "POST", { proceedingId : proceeding.id, filingId : foreign.id, documentTitle : "Wrong", serviceMethod : "post", servedOn : yesterday, servedOnName : "Someone" }, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/document-services", "POST", { proceedingId : proceeding.id, documentTitle : "Nobody", serviceMethod : "post", servedOn : yesterday }, clerkToken ).status ).toBe( 422 );

					var shown = call( "/api/v1/proceedings/#proceeding.id#", "GET", {}, clerkToken ).body.data;

					expect( shown.filings.len() ).toBe( 1 );
					expect( shown.services.len() ).toBe( 1 );
				} );

			} );

			describe( "the calendar", function(){

				it( "shows events, deadlines and hearings between two days", function(){
					var matter     = openMatter( "Cal Endar", "Calendar test" );
					var proceeding = call( "/api/v1/proceedings", "POST", { matterId : matter.id, title : "Endar v Example", courtName : "Local Court of NSW" }, clerkToken ).body.data;

					var unassigned = call( "/api/v1/hearings", "POST", { proceedingId : proceeding.id, listedOn : inTwoWeeks, listedTime : "10:00" }, clerkToken ).body.data;
					var appearing  = call( "/api/v1/hearings", "POST", { proceedingId : proceeding.id, listedOn : inTwoWeeks, listedTime : "11:00", appearingStaffId : lawyerB.id }, clerkToken ).body.data;
					call( "/api/v1/deadlines", "POST", deadlineInput( matter.id ), clerkToken );

					var meeting = call( "/api/v1/calendar-events", "POST", { title : "Client meeting", matterId : matter.id, startsOn : inTwoWeeks, startsTime : "14:00", endsTime : "15:00", staffId : lawyerB.id }, clerkToken );
					var firmDay = call( "/api/v1/calendar-events", "POST", { title : "Practice meeting", kind : "meeting", startsOn : inTwoWeeks }, clerkToken );

					expect( meeting.status ).toBe( 201, serializeJSON( meeting.body ) );
					expect( firmDay.status ).toBe( 201 );
					expect( call( "/api/v1/calendar-events", "POST", { title : "Backwards", startsOn : inTwoWeeks, startsTime : "15:00", endsTime : "14:00" }, clerkToken ).status ).toBe( 422 );

					var day   = call( "/api/v1/calendar?from=#inTwoWeeks#&to=#inTwoWeeks#&matterId=#matter.id#", "GET", {}, clerkToken );
					var types = day.body.data.map( ( i ) => i.type );

					expect( day.status ).toBe( 200, serializeJSON( day.body ) );
					expect( types ).toInclude( "event" );
					expect( types ).toInclude( "deadline" );
					expect( types ).toInclude( "hearing" );
					expect( call( "/api/v1/calendar?from=#inTwoWeeks#&to=#inTwoWeeks#&mine=true&kinds=event", "GET", {}, clerkToken ).body.data.map( ( i ) => i.title ) ).toBe( [ "Client meeting" ] );

					// The dashboard's hearings: only those the user is appearing at.
					var appearances = call( "/api/v1/calendar?mine=true&kinds=hearing", "GET", {}, clerkToken ).body.data.map( ( i ) => i.id );

					expect( appearances ).toInclude( appearing.id );
					expect( appearances ).notToInclude( unassigned.id );
					expect( call( "/api/v1/calendar?from=2027-01-01&to=2027-12-31", "GET", {}, clerkToken ).status ).toBe( 422 );
				} );

			} );

			describe( "work with nobody on it", function(){

				it( "tells only the matter's responsible lawyer, until someone is put on it", function(){
					var leaver     = staffRecords.insert( firm.getId(), { firstName : "Lee", lastName : "Leaver", status : "active" } );
					var matter     = openMatter( "Nora Nobody", "Unassigned test", lawyerB.id );
					var proceeding = call( "/api/v1/proceedings", "POST", { matterId : matter.id, title : "Nobody v Example", courtName : "Local Court of NSW" }, ownerToken ).body.data;
					var hearing    = function( struct changes = {} ){
						var input = { proceedingId : proceeding.id, listedOn : inTwoWeeks };

						input.append( arguments.changes );

						return call( "/api/v1/hearings", "POST", input, ownerToken ).body.data;
					};
					var overdue = call( "/api/v1/deadlines", "POST", deadlineInput( matter.id, { dueOn : yesterday } ), ownerToken ).body.data;
					var left    = call( "/api/v1/deadlines", "POST", deadlineInput( matter.id, { responsibleStaffId : leaver.id } ), ownerToken ).body.data;
					var taken   = call( "/api/v1/deadlines", "POST", deadlineInput( matter.id, { responsibleStaffId : lawyerA.id } ), ownerToken ).body.data;
					var open    = hearing();
					var gone    = hearing( { appearingStaffId : leaver.id } );
					var covered = hearing( { appearingStaffId : lawyerA.id } );
					var vacated = hearing();

					expect( call( "/api/v1/hearings/#vacated.id#/vacate", "POST", { reason : "Settled." }, ownerToken ).status ).toBe( 200 );
					queryExecute( "UPDATE staff SET status = 'inactive' WHERE id = :id", { id : leaver.id } );

					expect( unassigned( "deadlines", clerkToken ) ).toBe( [ overdue.id, left.id ] );
					expect( unassigned( "calendar", clerkToken, "&kinds=hearing" ) ).toBe( [ open.id, gone.id ] );

					// All kinds: the overdue one is before the span, and appointments have no place here.
					var all = call( "/api/v1/calendar?unassigned=true", "GET", {}, clerkToken ).body.data;

					expect( all.map( ( i ) => i.type ) ).notToInclude( "event" );
					expect( all.filter( ( i ) => i.type == "deadline" ).map( ( i ) => i.id ) ).toBe( [ left.id ] );

					// The owner may see the matter, but it has a lawyer to tell.
					expect( unassigned( "deadlines", ownerToken ) ).notToInclude( overdue.id );
					expect( unassigned( "calendar", ownerToken, "&kinds=hearing" ) ).notToInclude( open.id );
					expect( unassigned( "deadlines", otherOwnerToken, "", "#PREFIX#two.test" ) ).toBe( [] );
					expect( unassigned( "calendar", otherOwnerToken, "", "#PREFIX#two.test" ) ).toBe( [] );

					expect( call( "/api/v1/deadlines/#overdue.id#", "PATCH", { responsibleStaffId : lawyerA.id }, ownerToken ).status ).toBe( 200 );
					expect( call( "/api/v1/hearings/#open.id#", "PATCH", { appearingStaffId : lawyerA.id }, ownerToken ).status ).toBe( 200 );
					expect( unassigned( "deadlines", clerkToken ) ).toBe( [ left.id ] );
					expect( unassigned( "calendar", clerkToken, "&kinds=hearing" ) ).toBe( [ gone.id ] );

					// Walled off, even the responsible lawyer sees neither.
					expect( call( "/api/v1/matter-access", "POST", { matterId : matter.id, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBe( 201 );
					expect( unassigned( "deadlines", clerkToken ) ).toBe( [] );
					expect( unassigned( "calendar", clerkToken ) ).toBe( [] );
				} );

				it( "tells the owner, and only the owner, when the matter has no lawyer to tell", function(){
					var matter     = openMatter( "Olaf Orphan", "No lawyer test" );
					var proceeding = call( "/api/v1/proceedings", "POST", { matterId : matter.id, title : "Orphan v Example", courtName : "Local Court of NSW" }, ownerToken ).body.data;
					var hearing    = call( "/api/v1/hearings", "POST", { proceedingId : proceeding.id, listedOn : inTwoWeeks }, ownerToken ).body.data;
					var deadline   = call( "/api/v1/deadlines", "POST", deadlineInput( matter.id ), ownerToken ).body.data;
					var staffIt    = function( required numeric staffId ){
						queryExecute(
							"UPDATE matters SET responsible_staff_id = :staffId WHERE id = :id",
							{ staffId : arguments.staffId, id : matter.id }
						);
					};
					var expectOwnerTold = function( required boolean told ){
						expect( unassigned( "deadlines", ownerToken, "&matterId=#matter.id#" ) ).toBe( arguments.told ? [ deadline.id ] : [] );
						expect( unassigned( "calendar", ownerToken, "&kinds=hearing&matterId=#matter.id#" ) ).toBe( arguments.told ? [ hearing.id ] : [] );
					};

					expectOwnerTold( true );
					expect( unassigned( "deadlines", clerkToken, "&matterId=#matter.id#" ) ).toBe( [] );
					expect( unassigned( "calendar", clerkToken, "&matterId=#matter.id#" ) ).toBe( [] );
					expect( unassigned( "deadlines", otherOwnerToken, "", "#PREFIX#two.test" ) ).toBe( [] );

					// A lawyer with no sign-in, or who has left, is told nothing: still the owner's.
					var noLogin = staffRecords.insert( firm.getId(), { firstName : "Nell", lastName : "Nologin", status : "active" } );

					staffIt( noLogin.id );
					expectOwnerTold( true );

					staffIt( lawyerB.id );
					expectOwnerTold( false );
					expect( unassigned( "deadlines", clerkToken, "&matterId=#matter.id#" ) ).toBe( [ deadline.id ] );

					queryExecute( "UPDATE staff SET status = 'inactive' WHERE id = :id", { id : lawyerB.id } );

					try {
						expectOwnerTold( true );
					} finally {
						queryExecute( "UPDATE staff SET status = 'active' WHERE id = :id", { id : lawyerB.id } );
					}

					// The owner's own wall still holds.
					staffIt( noLogin.id );
					queryExecute(
						"UPDATE matters SET restricted = 1 WHERE id = :id",
						{ id : matter.id }
					);
					expect( unassigned( "deadlines", ownerToken ) ).notToInclude( deadline.id );
					expect( unassigned( "calendar", ownerToken, "&kinds=hearing" ) ).notToInclude( hearing.id );
				} );

			} );

			describe( "walls and firms", function(){

				it( "hides a walled matter's deadlines, proceedings and diary entries", function(){
					var matter     = openMatter( "Wanda Wall", "Walled court work" );
					var proceeding = call( "/api/v1/proceedings", "POST", { matterId : matter.id, title : "Wall v Example", courtName : "Local Court of NSW" }, ownerToken ).body.data;
					var hearing    = call( "/api/v1/hearings", "POST", { proceedingId : proceeding.id, listedOn : inTwoWeeks }, ownerToken ).body.data;
					var deadline   = call( "/api/v1/deadlines", "POST", deadlineInput( matter.id, { title : "Hidden deadline" } ), ownerToken ).body.data;
					var event      = call( "/api/v1/calendar-events", "POST", { title : "Hidden meeting", matterId : matter.id, startsOn : inTwoWeeks }, ownerToken ).body.data;
					var open       = call( "/api/v1/calendar-events", "POST", { title : "Open meeting", startsOn : inTwoWeeks }, ownerToken ).body.data;

					expect( call( "/api/v1/matter-access", "POST", { matterId : matter.id, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBe( 201 );
					expect( call( "/api/v1/deadlines/#deadline.id#", "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/proceedings/#proceeding.id#", "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/hearings/#hearing.id#/adjourn", "POST", { listedOn : inThreeWeeks, reason : "Sneaky" }, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/calendar-events/#event.id#", "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/deadlines?status=all", "GET", {}, clerkToken ).body.data.map( ( d ) => d.id ) ).notToInclude( deadline.id );

					var diary = call( "/api/v1/calendar?from=#inTwoWeeks#&to=#inTwoWeeks#", "GET", {}, clerkToken ).body.data.map( ( i ) => i.title );

					expect( diary ).toInclude( "Open meeting" );
					expect( diary ).notToInclude( "Hidden meeting" );
					expect( diary ).notToInclude( "Hidden deadline" );
					expect( diary ).notToInclude( "Wall v Example" );

					// Nor can a walled-out person be made responsible for its work.
					expect( call( "/api/v1/deadlines", "POST", deadlineInput( matter.id, { responsibleStaffId : lawyerB.id } ), ownerToken ).status ).toBe( 422 );
				} );

				it( "hides a proceeding shared with a walled matter from those kept out of it", function(){
					var walled     = openMatter( "Wes Walled", "Walled side" );
					var openOne    = openMatter( "Opal Open", "Open side" );
					var proceeding = call( "/api/v1/proceedings", "POST", { matterId : walled.id, title : "Shared v Example", courtName : "Local Court of NSW" }, ownerToken ).body.data;

					call( "/api/v1/hearings", "POST", { proceedingId : proceeding.id, listedOn : inTwoWeeks }, ownerToken );
					expect( call( "/api/v1/matter-access", "POST", { matterId : walled.id, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBe( 201 );

					// Linking an open matter must not open the proceeding to the clerk.
					var linked = call( "/api/v1/matter-proceedings", "POST", { proceedingId : proceeding.id, matterId : openOne.id }, ownerToken );

					expect( linked.status ).toBe( 201, serializeJSON( linked.body ) );
					expect( call( "/api/v1/proceedings/#proceeding.id#", "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/proceedings?matterId=#openOne.id#", "GET", {}, clerkToken ).body.data.map( ( p ) => p.id ) ).notToInclude( proceeding.id );
					expect( call( "/api/v1/calendar?from=#inTwoWeeks#&to=#inTwoWeeks#", "GET", {}, clerkToken ).body.data.map( ( i ) => i.title ) ).notToInclude( "Shared v Example" );
					expect( call( "/api/v1/matter-proceedings/#linked.body.data.matters[ 1 ].id#", "DELETE", {}, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/hearings", "POST", { proceedingId : proceeding.id, listedOn : inThreeWeeks }, clerkToken ).status ).toBe( 404 );

					// Nor does the clerk's own deadline on the open matter name it.
					var named = call( "/api/v1/deadlines", "POST", deadlineInput( openOne.id, { proceedingId : proceeding.id } ), ownerToken );

					expect( named.status ).toBe( 201, serializeJSON( named.body ) );
					expect( named.body.data.proceedingTitle ).toBe( "Shared v Example" );
					expect( call( "/api/v1/deadlines/#named.body.data.id#", "GET", {}, clerkToken ).body.data.proceedingTitle ).toBe( "" );
					expect( call( "/api/v1/deadlines", "POST", deadlineInput( openOne.id, { proceedingId : proceeding.id } ), clerkToken ).status ).toBe( 422 );
				} );

				it( "keeps one firm's court work away from another", function(){
					var matter     = openMatter( "Iris Isolated", "Isolation test" );
					var proceeding = call( "/api/v1/proceedings", "POST", { matterId : matter.id, title : "Isolated v Example", courtName : "Local Court of NSW" }, ownerToken ).body.data;
					var hearing    = call( "/api/v1/hearings", "POST", { proceedingId : proceeding.id, listedOn : inTwoWeeks }, ownerToken ).body.data;
					var order      = call( "/api/v1/court-orders", "POST", { proceedingId : proceeding.id, madeOn : yesterday, summary : "Ours" }, ownerToken ).body.data;
					var duty       = call( "/api/v1/court-order-obligations", "POST", { courtOrderId : order.id, description : "Ours", pageReference : "p 1" }, clerkToken ).body.data;
					var filing     = call( "/api/v1/document-filings", "POST", { proceedingId : proceeding.id, documentTitle : "Ours" }, ownerToken ).body.data;
					var deadline   = call( "/api/v1/deadlines", "POST", deadlineInput( matter.id ), clerkToken ).body.data;
					var event      = call( "/api/v1/calendar-events", "POST", { title : "Ours alone", startsOn : inTwoWeeks }, ownerToken ).body.data;
					var host       = "#PREFIX#two.test";
					var outsider   = call( "/api/v1/contacts", "POST", { kind : "individual", individual : { givenNames : "Olga", familyName : "Outside" } }, otherOwnerToken, host ).body.data;

					expect( call( "/api/v1/deadlines/#deadline.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/deadlines/#deadline.id#", "PATCH", { title : "Taken" }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/deadlines/#deadline.id#/verify", "POST", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/deadlines", "POST", deadlineInput( matter.id ), otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/proceedings/#proceeding.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/proceedings/#proceeding.id#", "PATCH", { title : "Taken" }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/hearings/#hearing.id#/adjourn", "POST", { listedOn : inThreeWeeks, reason : "Taken" }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/hearings", "POST", { proceedingId : proceeding.id, listedOn : inTwoWeeks }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/court-orders/#order.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/court-order-obligations/#duty.id#/verify", "POST", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/document-filings/#filing.id#", "PATCH", { documentTitle : "Taken" }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/calendar-events/#event.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/calendar-events/#event.id#", "DELETE", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/calendar?from=#inTwoWeeks#&to=#inTwoWeeks#", "GET", {}, otherOwnerToken, host ).body.data.map( ( i ) => i.title ) ).notToInclude( "Ours alone" );

					expect( call( "/api/v1/deadlines/#deadline.id#/reschedule", "POST", { dueOn : inThreeWeeks, reason : "Taken" }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/deadlines/#deadline.id#/complete", "POST", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/deadlines/#deadline.id#/vacate", "POST", { reason : "Taken" }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/deadlines?matterId=#matter.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/proceedings?matterId=#matter.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/matter-proceedings/#proceeding.matters[ 1 ].id#", "DELETE", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/court-orders/#order.id#", "PATCH", { summary : "Taken" }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/court-orders/#order.id#", "DELETE", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/court-order-obligations/#duty.id#", "PATCH", { description : "Taken" }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/court-order-obligations/#duty.id#", "DELETE", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/document-filings/#filing.id#", "DELETE", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/document-services", "POST", { proceedingId : proceeding.id, documentTitle : "Taken", serviceMethod : "post", servedOn : yesterday, servedOnName : "X" }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/calendar-events/#event.id#", "PATCH", { title : "Taken" }, otherOwnerToken, host ).status ).toBe( 404 );

					// Nor can firm A use firm B's staff.
					expect( call( "/api/v1/deadlines", "POST", deadlineInput( matter.id, { responsibleStaffId : outsideStaff.id } ), ownerToken ).status ).toBe( 422 );
					expect( call( "/api/v1/hearings", "POST", { proceedingId : proceeding.id, listedOn : inTwoWeeks, appearingStaffId : outsideStaff.id }, ownerToken ).status ).toBe( 422 );
					expect( call( "/api/v1/calendar-events", "POST", { title : "Theirs", startsOn : inTwoWeeks, staffId : outsideStaff.id }, ownerToken ).status ).toBe( 422 );

					// Nor can firm A put firm B's contact on its proceeding.
					expect( call( "/api/v1/proceeding-participants", "POST", { proceedingId : proceeding.id, contactId : outsider.id, role : "defendant" }, ownerToken ).status ).toBe( 422 );

					// Nothing changed.
					expect( call( "/api/v1/deadlines/#deadline.id#", "GET", {}, ownerToken ).body.data.title ).toBe( "File defence" );
					expect( call( "/api/v1/proceedings/#proceeding.id#", "GET", {}, ownerToken ).body.data.title ).toBe( "Isolated v Example" );
					expect( call( "/api/v1/proceedings/#proceeding.id#", "GET", {}, ownerToken ).body.data.hearings[ 1 ].status ).toBe( "listed" );
				} );

			} );

		} );
	}

	/* ----------------------------------------------------------- helpers */

	/** A court deadline on the matter, due in two weeks, with these changes. */
	/** Ids of the work with nobody on it that this user is told about. */
	private array function unassigned( required string resource, required string token, string more = "", string host = "#PREFIX#one.test" ){
		var res = call( "/api/v1/#arguments.resource#?unassigned=true#arguments.more#", "GET", {}, arguments.token, arguments.host );

		expect( res.status ).toBe( 200, serializeJSON( res.body ) );

		return res.body.data.map( ( i ) => i.id );
	}

	private struct function deadlineInput( required numeric matterId, struct changes = {} ){
		var input = {
			matterId        : arguments.matterId,
			title           : "File defence",
			kind            : "court",
			dueOn           : inTwoWeeks,
			sourceType      : "court_order",
			sourceReference : "Order 3 of 12 May 2026, page 2"
		};

		input.append( arguments.changes );

		return input;
	}

	private numeric function contact( required string givenNames, required string familyName ){
		var res = call( "/api/v1/contacts", "POST", { kind : "individual", individual : { givenNames : arguments.givenNames, familyName : arguments.familyName } }, ownerToken );

		expect( res.status ).toBe( 201, serializeJSON( res.body ) );

		return res.body.data.id;
	}

	private numeric function organisation( required string legalName ){
		var res = call( "/api/v1/contacts", "POST", { kind : "organisation", organisation : { legalName : arguments.legalName } }, ownerToken );

		expect( res.status ).toBe( 201, serializeJSON( res.body ) );

		return res.body.data.id;
	}

	/** An enquiry with this prospective client, cleared and accepted. */
	private struct function acceptedEnquiry( required string clientName ){
		var enquiry = intakeService.create(
			firm.getId(),
			{ parties : [ { givenNames : listFirst( arguments.clientName, " " ), familyName : listRest( arguments.clientName, " " ) } ] }
		);
		var check = conflictService.run( firm.getId(), enquiry.id, ownerUser );

		conflictService.decide( firm.getId(), check.id, { outcome : "no_conflict", reasons : "Checked." }, ownerUser );

		return intakeService.accept( firm.getId(), enquiry.id, 0 );
	}

	private struct function openMatter( required string clientName, required string title, numeric responsibleId = 0 ){
		var input = { enquiryId : acceptedEnquiry( arguments.clientName ).id, title : arguments.title };

		if ( arguments.responsibleId > 0 ) {
			input[ "responsibleStaffId" ] = arguments.responsibleId;
		}

		var res = call( "/api/v1/matters", "POST", input, ownerToken );

		expect( res.status ).toBe( 201, serializeJSON( res.body ) );

		return res.body.data;
	}

	private struct function call(
		required string uri,
		string method = "GET",
		struct params = {},
		string token  = "",
		string host   = "#PREFIX#one.test"
	){
		setup();

		var headers = { "Host" : arguments.host };

		if ( len( arguments.token ) ) {
			headers[ "Authorization" ] = "Bearer " & arguments.token;
		}

		var event = this.request( route = arguments.uri, params = arguments.params, headers = headers, method = arguments.method );
		var body  = event.getRenderedContent();

		return {
			"status" : event.getStatusCode(),
			"body"   : isJSON( body ) ? deserializeJSON( body ) : {}
		};
	}

	/**
	 * Matters go first, then the firms: deleting a firm that still holds
	 * matters in one statement can pass MySQL's limit on how many tables one
	 * cascade may touch.
	 */
	private function cleanup(){
		var firmIds = "SELECT id FROM firms WHERE slug LIKE :p";

		queryExecute( "DELETE FROM proceedings WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "DELETE FROM calendar_events WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "UPDATE matters SET parent_matter_id = NULL WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "DELETE FROM matters WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "DELETE FROM firms WHERE slug LIKE :p", { p : PREFIX & "%" } );
	}

}
