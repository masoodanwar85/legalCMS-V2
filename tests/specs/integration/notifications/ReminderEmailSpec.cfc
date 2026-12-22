/**
 * Reminder emails (A07, B06.5, B07.5): task and deadline reminders are
 * emailed once to the people they are for, never to someone the matter's
 * wall hides it from or to another firm, not to anyone who turned them off,
 * and a failed send is tried again.
 *
 * The mail service is replaced with a mock, so what would have been sent can
 * be read. Fixtures are invented names and `.test` addresses.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-remind-";
	variables.ONE    = "zzt-remind-one.test";
	variables.TWO    = "zzt-remind-two.test";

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

		variables.firm  = firms.createFirm( name = "Remind One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Remind Two", slug = PREFIX & "two" );
		firms.addDomain( firm.getId(), ONE, true );
		firms.addDomain( other.getId(), TWO, true );
		roles.seedDefaultRolesForFirm( firm.getId() );
		roles.seedDefaultRolesForFirm( other.getId() );

		variables.owner = users.createUser( firm.getId(), "Owner", "o@#ONE#", "demo-password-123" );
		users.assignRole( owner.getId(), roles.getRoleBySlugForFirm( "owner", firm.getId() ).getId() );
		variables.clerk = users.createUser( firm.getId(), "Clerk", "c@#ONE#", "demo-password-123" );
		users.assignRole( clerk.getId(), roles.getRoleBySlugForFirm( "staff", firm.getId() ).getId() );
		variables.otherOwner = users.createUser( other.getId(), "Other", "o@#TWO#", "demo-password-123" );
		users.assignRole( otherOwner.getId(), roles.getRoleBySlugForFirm( "owner", other.getId() ).getId() );

		variables.ownerToken      = tokens.issue( firmId = firm.getId(), userId = owner.getId(), name = "Owner" ).getPlainToken();
		variables.clerkToken      = tokens.issue( firmId = firm.getId(), userId = clerk.getId(), name = "Clerk" ).getPlainToken();
		variables.otherOwnerToken = tokens.issue( firmId = other.getId(), userId = otherOwner.getId(), name = "Other" ).getPlainToken();

		variables.ownerUser = { id : owner.getId(), name : "Owner" };
		variables.lawyerA   = staffRecords.insert( firm.getId(), { firstName : "Avery", lastName : "Assigned", status : "active", userId : owner.getId() } );
		variables.lawyerB   = staffRecords.insert( firm.getId(), { firstName : "Bailey", lastName : "Boss", status : "active", userId : clerk.getId() } );

		variables.today   = dateTimeFormat( now(), "yyyy-mm-dd", firm.getTimezone() );
		variables.service = prepareMock( getInstance( "ReminderEmailService@core" ) );
	}

	function afterAll(){
		service.$property( propertyName = "mail", mock = getInstance( "MailService@core" ) );
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "Reminder emails", function(){

			beforeEach( function( currentSpec ){
				setup();
				// Every spec starts with nothing waiting, so counts are its own.
				queryExecute( "UPDATE tasks SET remind_on = NULL WHERE firm_id IN ( :a, :b )", { a : firm.getId(), b : other.getId() } );
				queryExecute( "UPDATE deadlines SET remind_days_before = NULL WHERE firm_id IN ( :a, :b )", { a : firm.getId(), b : other.getId() } );
				queryExecute( "DELETE FROM practising_certificates WHERE firm_id IN ( :a, :b )", { a : firm.getId(), b : other.getId() } );
				queryExecute( "DELETE FROM contact_verifications WHERE firm_id IN ( :a, :b )", { a : firm.getId(), b : other.getId() } );
				queryExecute( "DELETE FROM notification_preferences WHERE firm_id IN ( :a, :b )", { a : firm.getId(), b : other.getId() } );
				variables.mailMock = createEmptyMock( "core.models.mail.MailService" ).$( "send", "sent" ).$( "isConfigured", true );
				service.$property( propertyName = "mail", mock = mailMock );
			} );

			it( "emails a task's reminder to its assignee once", function(){
				var matter = openMatter( "Tara Task", "Task reminder" );
				var task   = newTask( matter.id, "Draft the will", lawyerA.id );

				expect( service.sendForFirm( firm, today ) ).toBe( 1 );
				expect( mailMock.$count( "send" ) ).toBe( 1 );

				var sent = mailMock.$callLog().send[ 1 ];

				expect( sent.to ).toBe( owner.getEmail() );
				expect( sent.subject ).toInclude( "1 reminder" );
				expect( sent.body ).toInclude( "Draft the will" );
				expect( sent.body ).toInclude( matter.matterNumber );
				expect( sent.body ).toInclude( "://#ONE#/tasks/#task.id#" );

				expect( service.sendForFirm( firm, today ) ).toBe( 0 );
				expect( mailMock.$count( "send" ) ).toBe( 1 );
			} );

			it( "reminds again when the task is given a new reminder date", function(){
				var matter = openMatter( "Rhea Remind", "New date" );
				var task   = newTask( matter.id, "Chase the valuer", lawyerA.id );

				service.sendForFirm( firm, today );

				var yesterday = dateFormat( dateAdd( "d", -1, today ), "yyyy-mm-dd" );

				expect( call( "/api/v1/tasks/#task.id#", "PATCH", { remindOn : yesterday, version : task.version }, ownerToken ).status ).toBe( 200 );
				expect( service.sendForFirm( firm, today ) ).toBe( 1 );
			} );

			it( "emails a deadline's reminder to its responsible person, and puts everything for one person in one email", function(){
				var matter = openMatter( "Dana Deadline", "Deadline reminder" );

				newTask( matter.id, "Brief counsel", lawyerB.id );

				var deadline = call( "/api/v1/deadlines", "POST", {
					matterId           : matter.id,
					title              : "File defence",
					kind               : "court",
					dueOn              : dateFormat( dateAdd( "d", 3, today ), "yyyy-mm-dd" ),
					sourceType         : "court_order",
					sourceReference    : "Order 3, page 2",
					remindDaysBefore   : 5,
					responsibleStaffId : lawyerB.id
				}, ownerToken );

				expect( deadline.status ).toBe( 201, serializeJSON( deadline.body ) );
				expect( service.sendForFirm( firm, today ) ).toBe( 1 );

				var sent = mailMock.$callLog().send[ 1 ];

				expect( sent.to ).toBe( clerk.getEmail() );
				expect( sent.subject ).toInclude( "2 reminders" );
				expect( sent.body ).toInclude( "File defence" );
				expect( sent.body ).toInclude( "Brief counsel" );
				expect( sent.body ).toInclude( "/deadlines/#deadline.body.data.id#" );
			} );

			it( "sends nothing for a reminder date still to come", function(){
				var matter = openMatter( "Fifi Future", "Not yet" );

				newTask( matter.id, "Later", lawyerA.id, dateFormat( dateAdd( "d", 2, today ), "yyyy-mm-dd" ) );

				expect( service.sendForFirm( firm, today ) ).toBe( 0 );
			} );

			it( "sends nothing to someone the matter's wall shuts out, and tells the responsible person instead", function(){
				var matter = openMatter( "Wally Walled", "Walled reminder" );

				newTask( matter.id, "Hidden task", lawyerB.id );

				expect( call( "/api/v1/matter-access", "POST", { matterId : matter.id, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBe( 201 );
				expect( service.sendForFirm( firm, today ) ).toBe( 1 );

				var sent = mailMock.$callLog().send[ 1 ];

				// The assignee is walled out, so the matter's responsible person
				// (the owner) is told: a reminder nobody gets is the failure.
				expect( sent.to ).toBe( owner.getEmail() );
				expect( sent.body ).toInclude( "Hidden task" );

				for ( var each in mailMock.$callLog().send ) {
					expect( each.to ).notToBe( clerk.getEmail() );
				}
			} );

			it( "lets a person turn reminder emails off, and back on, from their profile", function(){
				var matter = openMatter( "Opal Optout", "Opt out" );

				newTask( matter.id, "Quiet task", lawyerA.id );

				expect( call( "/api/v1/profile", "GET", {}, ownerToken ).body.data.notifications.emailReminders ).toBeTrue();

				var off = call( "/api/v1/profile/notifications", "PUT", { emailReminders : false }, ownerToken );

				expect( off.status ).toBe( 200, serializeJSON( off.body ) );
				expect( off.body.data.emailReminders ).toBeFalse();
				expect( call( "/api/v1/profile", "GET", {}, ownerToken ).body.data.notifications.emailReminders ).toBeFalse();
				// Only the owner's own setting changed.
				expect( call( "/api/v1/profile", "GET", {}, clerkToken ).body.data.notifications.emailReminders ).toBeTrue();
				expect( service.sendForFirm( firm, today ) ).toBe( 0 );

				expect( call( "/api/v1/profile/notifications", "PUT", { emailReminders : true }, ownerToken ).status ).toBe( 200 );
				expect( service.sendForFirm( firm, today ) ).toBe( 1 );
			} );

			it( "refuses a setting that is not true or false, and anyone not signed in", function(){
				expect( call( "/api/v1/profile/notifications", "PUT", { emailReminders : "sometimes" }, ownerToken ).status ).toBe( 422 );
				expect( call( "/api/v1/profile/notifications", "PUT", { emailReminders : 1 }, ownerToken ).status ).toBe( 422 );
				expect( call( "/api/v1/profile/notifications", "PUT", {}, ownerToken ).status ).toBe( 422 );
				expect( call( "/api/v1/profile/notifications", "PUT", { emailReminders : false } ).status ).toBe( 401 );
			} );

			it( "tries a failed send again on the next run, and then only once more", function(){
				var matter = openMatter( "Fern Failure", "Retry" );

				newTask( matter.id, "Try again", lawyerA.id );

				var broken = createEmptyMock( "core.models.mail.MailService" )
					.$( method = "send", throwException = true, throwType = "Mail.SendFailed", throwMessage = "The email could not be sent." )
					.$( "isConfigured", true );

				service.$property( propertyName = "mail", mock = broken );

				expect( service.sendForFirm( firm, today ) ).toBe( 0 );

				var rows = queryExecute(
					"SELECT status, attempts FROM notification_deliveries WHERE firm_id = :f AND user_id = :u AND dedupe_key LIKE 'task:%'",
					{ f : firm.getId(), u : owner.getId() },
					{ returntype : "array" }
				).filter( ( row ) => row.status == "failed" );

				expect( rows.len() ).toBe( 1 );
				expect( rows[ 1 ].attempts ).toBe( 1 );

				service.$property( propertyName = "mail", mock = mailMock );

				expect( service.sendForFirm( firm, today ) ).toBe( 1 );
				expect( service.sendForFirm( firm, today ) ).toBe( 0 );
			} );

			it( "never sends one firm's reminders to another firm", function(){
				var matter = openMatter( "Ida Isolated", "Isolation" );

				newTask( matter.id, "Ours alone", lawyerA.id );

				expect( service.sendForFirm( other, today ) ).toBe( 0 );
				expect( mailMock.$count( "send" ) ).toBe( 0 );

				expect( service.sendForFirm( firm, today ) ).toBe( 1 );

				for ( var sent in mailMock.$callLog().send ) {
					expect( sent.to ).notToBe( otherOwner.getEmail() );
				}

				// Firm B's own setting never reads or writes firm A's row.
				call( "/api/v1/profile/notifications", "PUT", { emailReminders : false }, otherOwnerToken, TWO );

				expect( queryExecute(
					"SELECT COUNT(*) AS n FROM notification_preferences WHERE firm_id = :f",
					{ f : firm.getId() },
					{ returntype : "array" }
				)[ 1 ].n ).toBe( 0 );
			} );

			describe( "practising certificates", function(){

				it( "reminds the holder and whoever keeps staff records, once at each step, and shows it on their dashboards", function(){
					newCertificate( lawyerB.id, inDays( 40 ) );

					// The clerk holds it; the owner may change staff records.
					expect( service.sendForFirm( firm, today ) ).toBe( 2 );
					expect( mailMock.$callLog().send.map( ( m ) => m.to ).sort( "text" ) ).toBe( [ clerk.getEmail(), owner.getEmail() ] );
					expect( mailMock.$callLog().send[ 1 ].body ).toInclude( "Bailey Boss: NSW practising certificate" );
					expect( mailMock.$callLog().send[ 1 ].body ).toInclude( "in 40 days" );
					expect( mailMock.$callLog().send[ 1 ].body ).toInclude( "/admin/staff?person=#lawyerB.id#" );

					expect( service.sendForFirm( firm, today ) ).toBe( 0 );
					expect( service.sendForFirm( firm, inDays( 5 ) ) ).toBe( 0 );
					expect( service.sendForFirm( firm, inDays( 10 ) ) ).toBe( 2 );
					expect( service.sendForFirm( firm, inDays( 35 ) ) ).toBe( 2 );
					expect( service.sendForFirm( firm, inDays( 40 ) ) ).toBe( 0 );
					expect( service.sendForFirm( firm, inDays( 41 ) ) ).toBe( 2 );
					expect( mailMock.$callLog().send.last().body ).toInclude( "Expired: was valid to" );
					expect( service.sendForFirm( firm, inDays( 90 ) ) ).toBe( 0 );

					for ( var token in [ ownerToken, clerkToken ] ) {
						var shown = call( "/api/v1/renewals", "GET", {}, token );

						expect( shown.status ).toBe( 200, serializeJSON( shown.body ) );
						expect( shown.body.data.len() ).toBe( 1 );
						expect( shown.body.data[ 1 ].title ).toInclude( "Bailey Boss" );
						expect( shown.body.data[ 1 ].overdue ).toBeFalse();
						expect( shown.body.data[ 1 ] ).notToHaveKey( "userIds" );
					}
				} );

				it( "does not show one person's certificate to a colleague who does not keep staff records", function(){
					newCertificate( lawyerA.id, inDays( 5 ) );

					expect( service.sendForFirm( firm, today ) ).toBe( 1 );
					expect( mailMock.$callLog().send[ 1 ].to ).toBe( owner.getEmail() );
					expect( call( "/api/v1/renewals", "GET", {}, clerkToken ).body.data ).toBeEmpty();
				} );

				it( "says nothing too early, once it is renewed, or about someone who has left", function(){
					newCertificate( lawyerA.id, inDays( 61 ) );
					expect( service.sendForFirm( firm, today ) ).toBe( 0 );

					newCertificate( lawyerB.id, inDays( 20 ) );
					newCertificate( lawyerB.id, inDays( 385 ) );
					expect( service.sendForFirm( firm, today ) ).toBe( 0 );

					// Another state's certificate is not a renewal of this one.
					newCertificate( lawyerB.id, inDays( 10 ), "VIC" );
					expect( service.sendForFirm( firm, today ) ).toBe( 2 );

					var leaver = staffRecords.insert( firm.getId(), { firstName : "Lee", lastName : "Leaver", status : "inactive" } );

					newCertificate( leaver.id, inDays( 3 ) );
					expect( service.sendForFirm( firm, today ) ).toBe( 0 );
				} );

				it( "never crosses to another firm, and needs a sign-in", function(){
					newCertificate( lawyerA.id, inDays( 5 ) );

					expect( service.sendForFirm( other, today ) ).toBe( 0 );
					expect( call( "/api/v1/renewals", "GET", {}, otherOwnerToken, TWO ).body.data ).toBeEmpty();
					expect( call( "/api/v1/renewals" ).status ).toBe( 401 );
				} );

			} );

			describe( "identity checks", function(){

				it( "reminds whoever recorded the check, and nobody else", function(){
					var contact = newContact( "Ivy Identity" );

					newCheck( contact.id, inDays( 20 ), clerkToken );

					expect( service.sendForFirm( firm, today ) ).toBe( 1 );
					expect( mailMock.$callLog().send[ 1 ].to ).toBe( clerk.getEmail() );
					expect( mailMock.$callLog().send[ 1 ].body ).toInclude( "Ivy Identity: identity check" );
					expect( mailMock.$callLog().send[ 1 ].body ).toInclude( "/contacts/#contact.id#" );
					expect( service.sendForFirm( firm, today ) ).toBe( 0 );

					expect( call( "/api/v1/renewals", "GET", {}, clerkToken ).body.data.len() ).toBe( 1 );
					expect( call( "/api/v1/renewals", "GET", {}, ownerToken ).body.data ).toBeEmpty();
				} );

				it( "goes to the staff member named on the check, and to the owners when nobody else can act", function(){
					newCheck( newContact( "Nora Named" ).id, inDays( 5 ), clerkToken, lawyerA.id );
					expect( service.sendForFirm( firm, today ) ).toBe( 1 );
					expect( mailMock.$callLog().send[ 1 ].to ).toBe( owner.getEmail() );

					// As a check recorded before the recorder was kept.
					queryExecute( "UPDATE contact_verifications SET staff_id = NULL, recorded_by_user_id = NULL, review_on = :d WHERE firm_id = :f", { d : inDays( -1 ), f : firm.getId() } );
					expect( service.sendForFirm( firm, today ) ).toBe( 1 );
					expect( mailMock.$callLog().send[ 2 ].to ).toBe( owner.getEmail() );
					expect( mailMock.$callLog().send[ 2 ].body ).toInclude( "Overdue: review was due" );
				} );

				it( "stops once the contact is checked again or archived, but not after a failed check", function(){
					var contact = newContact( "Rae Repeat" );

					newCheck( contact.id, inDays( 5 ), clerkToken );
					newCheck( contact.id, "", clerkToken, 0, "not_verified" );
					expect( service.sendForFirm( firm, today ) ).toBe( 1 );

					newCheck( contact.id, "", clerkToken );
					expect( call( "/api/v1/renewals", "GET", {}, clerkToken ).body.data ).toBeEmpty();

					var gone = newContact( "Archie Archived" );

					newCheck( gone.id, inDays( 5 ), clerkToken );
					call( "/api/v1/contacts/#gone.id#", "PATCH", { status : "archived" }, ownerToken );
					expect( service.sendForFirm( firm, today ) ).toBe( 0 );
				} );

			} );

		} );
	}

	/* -------------------------------------------------------------- helpers */

	private string function inDays( required numeric days ){
		return dateFormat( dateAdd( "d", arguments.days, today ), "yyyy-mm-dd" );
	}

	private function newCertificate( required numeric staffId, required string validTo, string jurisdiction = "NSW" ){
		var res = call( "/api/v1/practising-certificates", "POST", {
			staffId      : arguments.staffId,
			jurisdiction : arguments.jurisdiction,
			validFrom    : dateFormat( dateAdd( "yyyy", -1, arguments.validTo ), "yyyy-mm-dd" ),
			validTo      : arguments.validTo
		}, ownerToken );

		expect( res.status ).toBe( 201, serializeJSON( res.body ) );
	}

	private struct function newContact( required string name ){
		var res = call( "/api/v1/contacts", "POST", {
			kind       : "individual",
			individual : { givenNames : listFirst( arguments.name, " " ), familyName : listRest( arguments.name, " " ) }
		}, ownerToken );

		expect( res.status ).toBe( 201, serializeJSON( res.body ) );

		return res.body.data;
	}

	private function newCheck( required numeric contactId, required string reviewOn, required string token, numeric staffId = 0, string outcome = "verified" ){
		var res = call( "/api/v1/contact-verifications", "POST", {
			contactId          : arguments.contactId,
			verifiedOn         : dateFormat( dateAdd( "d", -2, today ), "yyyy-mm-dd" ),
			verificationMethod : "in_person",
			outcome            : arguments.outcome,
			reviewOn           : arguments.reviewOn,
			staffId            : arguments.staffId
		}, arguments.token );

		expect( res.status ).toBe( 201, serializeJSON( res.body ) );
	}

	/** A task assigned to the staff member, whose reminder date is today unless given. */
	private struct function newTask( required numeric matterId, required string title, required numeric staffId, string remindOn = "" ){
		var res = call( "/api/v1/tasks", "POST", {
			matterId        : arguments.matterId,
			title           : arguments.title,
			remindOn        : len( arguments.remindOn ) ? arguments.remindOn : variables.today,
			assigneeStaffId : arguments.staffId
		}, ownerToken );

		expect( res.status ).toBe( 201, serializeJSON( res.body ) );

		return res.body.data;
	}

	private struct function acceptedEnquiry( required string clientName ){
		var enquiry = intakeService.create(
			firm.getId(),
			{ parties : [ { givenNames : listFirst( arguments.clientName, " " ), familyName : listRest( arguments.clientName, " " ) } ] }
		);
		var check = conflictService.run( firm.getId(), enquiry.id, ownerUser );

		conflictService.decide( firm.getId(), check.id, { outcome : "no_conflict", reasons : "Checked." }, ownerUser );

		return intakeService.accept( firm.getId(), enquiry.id, 0 );
	}

	private struct function openMatter( required string clientName, required string title ){
		var res = call( "/api/v1/matters", "POST", { enquiryId : acceptedEnquiry( arguments.clientName ).id, title : arguments.title, responsibleStaffId : lawyerA.id }, ownerToken );

		expect( res.status ).toBe( 201, serializeJSON( res.body ) );

		return res.body.data;
	}

	private struct function call(
		required string uri,
		string method = "GET",
		struct params = {},
		string token  = "",
		string host   = variables.ONE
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

	/** Matters first, then firms: see WorkflowApiSpec. */
	private function cleanup(){
		var firmIds = "SELECT id FROM firms WHERE slug LIKE :p";

		queryExecute( "UPDATE matters SET parent_matter_id = NULL WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "DELETE FROM matters WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "DELETE FROM firms WHERE slug LIKE :p", { p : PREFIX & "%" } );
	}

}
