/**
 * Offices, departments, job titles, staff and practising certificates
 * (plan modules A01 and A02): each scoped to the host's firm, cross-firm
 * links refused by the service and by the database, deletes refused while in use.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-staff-";

	function beforeAll(){
		super.beforeAll();
		variables.tokens = getInstance( "ApiTokenService@core" );
		variables.firms  = getInstance( "FirmService@core" );
		variables.users  = getInstance( "UserService@core" );
		variables.roles  = getInstance( "RoleService@core" );
		cleanup();

		variables.firm  = firms.createFirm( name = "Staff One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Staff Two", slug = PREFIX & "two" );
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
	}

	function afterAll(){
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "Firm structure and staff", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			describe( "offices, departments and job titles", function(){

				it( "creates an office and lists it only for this firm", function(){
					var res = call( "/api/v1/offices", "POST", { name : "Sydney", code : "SYD", suburb : "Sydney", state : "NSW" }, ownerToken );

					expect( res.status ).toBe( 201 );
					expect( res.body.data.isActive ).toBeTrue();
					expect( res.body.data.version ).toBe( 1 );

					var mine   = call( "/api/v1/offices", "GET", {}, clerkToken );
					var theirs = call( "/api/v1/offices", "GET", {}, otherOwnerToken, "#PREFIX#two.test" );

					expect( mine.body.data.map( ( o ) => o.name ) ).toInclude( "Sydney" );
					expect( theirs.body.data.map( ( o ) => o.name ) ).notToInclude( "Sydney" );
				} );

				it( "refuses a duplicate name in the same firm, naming the field", function(){
					call( "/api/v1/departments", "POST", { name : "Litigation" }, ownerToken );
					var res = call( "/api/v1/departments", "POST", { name : "Litigation" }, ownerToken );

					expect( res.status ).toBe( 409 );
					expect( res.body.error.fieldErrors ).toHaveKey( "name" );
				} );

				it( "allows the same name in another firm", function(){
					call( "/api/v1/job-titles", "POST", { name : "Principal" }, ownerToken );
					var res = call( "/api/v1/job-titles", "POST", { name : "Principal" }, otherOwnerToken, "#PREFIX#two.test" );

					expect( res.status ).toBe( 201 );
				} );

				it( "answers 404 for another firm's office", function(){
					var theirs = call( "/api/v1/offices", "POST", { name : "Melbourne" }, otherOwnerToken, "#PREFIX#two.test" );
					var res    = call( "/api/v1/offices/" & theirs.body.data.id, "PATCH", { id : theirs.body.data.id, name : "Mine now" }, ownerToken );

					expect( res.status ).toBe( 404 );
				} );

				it( "refuses a bad email and an over-long code by field", function(){
					var res = call( "/api/v1/offices", "POST", { name : "Bad", email : "nope", code : repeatString( "X", 30 ) }, ownerToken );

					expect( res.status ).toBe( 422 );
					// One refusal at a time from the service; either field is named.
					expect( res.body.error ).toHaveKey( "fieldErrors" );
				} );

				it( "needs firm.structure.manage to change anything", function(){
					var res = call( "/api/v1/offices", "POST", { name : "Clerk's office" }, clerkToken );

					expect( res.status ).toBe( 403 );
				} );

				it( "refuses a stale edit", function(){
					var created = call( "/api/v1/departments", "POST", { name : "Wills" }, ownerToken ).body.data;
					call( "/api/v1/departments/" & created.id, "PATCH", { id : created.id, name : "Wills and Estates", version : 1 }, ownerToken );
					var res = call( "/api/v1/departments/" & created.id, "PATCH", { id : created.id, name : "Estates", version : 1 }, ownerToken );

					expect( res.status ).toBe( 409 );
					expect( res.body.error.code ).toBe( "stale" );
				} );

			} );

			describe( "staff", function(){

				it( "creates a person without a login, with offices, departments and a job title", function(){
					var office = call( "/api/v1/offices", "POST", { name : "Parramatta" }, ownerToken ).body.data;
					var dept   = call( "/api/v1/departments", "POST", { name : "Property" }, ownerToken ).body.data;
					var title  = call( "/api/v1/job-titles", "POST", { name : "Paralegal" }, ownerToken ).body.data;

					var res = call(
						"/api/v1/staff",
						"POST",
						{
							firstName     : "Jane",
							lastName      : "Citizen",
							initials      : "jc",
							isFeeEarner   : true,
							startedOn     : "2026-02-01",
							jobTitleId    : title.id,
							officeIds     : [ office.id ],
							departmentIds : [ dept.id ]
						},
						ownerToken
					);

					expect( res.status ).toBe( 201 );
					expect( res.body.data.displayName ).toBe( "Jane Citizen" );
					expect( res.body.data.initials ).toBe( "JC" );
					expect( res.body.data.userId ).toBe( "" );
					expect( res.body.data.startedOn ).toBe( "2026-02-01" );
					expect( res.body.data.jobTitle.name ).toBe( "Paralegal" );
					expect( res.body.data.offices[ 1 ].isPrimary ).toBeTrue();
					expect( res.body.data.departments[ 1 ].name ).toBe( "Property" );
				} );

				it( "names every missing required field", function(){
					var res = call( "/api/v1/staff", "POST", {}, ownerToken );

					expect( res.status ).toBe( 422 );
					expect( res.body.error.fieldErrors ).toHaveKey( "firstName" );
					expect( res.body.error.fieldErrors ).toHaveKey( "lastName" );
				} );

				it( "refuses another firm's office, and creates nobody", function(){
					var theirs = call( "/api/v1/offices", "POST", { name : "Their office" }, otherOwnerToken, "#PREFIX#two.test" ).body.data;
					var before = call( "/api/v1/staff", "GET", {}, ownerToken ).body.meta.total;

					var res = call( "/api/v1/staff", "POST", { firstName : "X", lastName : "Y", officeIds : [ theirs.id ] }, ownerToken );

					expect( res.status ).toBe( 422 );
					expect( res.body.error.fieldErrors ).toHaveKey( "officeIds" );
					expect( call( "/api/v1/staff", "GET", {}, ownerToken ).body.meta.total ).toBe( before );
				} );

				it( "refuses another firm's user as the login", function(){
					var res = call( "/api/v1/staff", "POST", { firstName : "X", lastName : "Y", userId : otherOwner.getId() }, ownerToken );

					expect( res.status ).toBe( 422 );
					expect( res.body.error.fieldErrors ).toHaveKey( "userId" );
				} );

				it( "links a login once only", function(){
					call( "/api/v1/staff", "POST", { firstName : "Clerk", lastName : "One", userId : clerk.getId() }, ownerToken );
					var res = call( "/api/v1/staff", "POST", { firstName : "Clerk", lastName : "Two", userId : clerk.getId() }, ownerToken );

					expect( res.status ).toBe( 422 );
					expect( res.body.error.fieldErrors ).toHaveKey( "userId" );
				} );

				it( "refuses giving someone an inactive office", function(){
					var office = call( "/api/v1/offices", "POST", { name : "Closed office", isActive : false }, ownerToken ).body.data;

					var res = call( "/api/v1/staff", "POST", { firstName : "X", lastName : "Y", officeIds : [ office.id ] }, ownerToken );

					expect( res.status ).toBe( 422 );
				} );

				it( "refuses an end date before the start date, and a date that does not exist", function(){
					var backwards = call( "/api/v1/staff", "POST", { firstName : "X", lastName : "Y", startedOn : "2026-03-01", endedOn : "2026-02-01" }, ownerToken );
					var noSuchDay = call( "/api/v1/staff", "POST", { firstName : "X", lastName : "Y", startedOn : "2026-02-31" }, ownerToken );

					expect( backwards.status ).toBe( 422 );
					expect( backwards.body.error.fieldErrors ).toHaveKey( "endedOn" );
					expect( noSuchDay.status ).toBe( 422 );
					expect( noSuchDay.body.error.fieldErrors ).toHaveKey( "startedOn" );
				} );

				it( "answers 404 for another firm's staff member", function(){
					var theirs = call( "/api/v1/staff", "POST", { firstName : "Their", lastName : "Person" }, otherOwnerToken, "#PREFIX#two.test" ).body.data;

					expect( call( "/api/v1/staff/" & theirs.id, "GET", { id : theirs.id }, ownerToken ).status ).toBe( 404 );
				} );

				it( "lets staff view the list but not add to it", function(){
					expect( call( "/api/v1/staff", "GET", {}, clerkToken ).status ).toBe( 200 );
					expect( call( "/api/v1/staff", "POST", { firstName : "X", lastName : "Y" }, clerkToken ).status ).toBe( 403 );
				} );

				it( "refuses to delete an office someone works from", function(){
					var office = call( "/api/v1/offices", "POST", { name : "Busy office" }, ownerToken ).body.data;
					call( "/api/v1/staff", "POST", { firstName : "Busy", lastName : "Person", officeIds : [ office.id ] }, ownerToken );

					var res = call( "/api/v1/offices/" & office.id, "DELETE", { id : office.id }, ownerToken );

					expect( res.status ).toBe( 409 );
				} );

				it( "replaces offices on update and bumps the version", function(){
					var a = call( "/api/v1/offices", "POST", { name : "Office A" }, ownerToken ).body.data;
					var b = call( "/api/v1/offices", "POST", { name : "Office B" }, ownerToken ).body.data;
					var person = call( "/api/v1/staff", "POST", { firstName : "Mover", lastName : "Person", officeIds : [ a.id ] }, ownerToken ).body.data;

					var res = call(
						"/api/v1/staff/" & person.id,
						"PATCH",
						{ id : person.id, officeIds : [ a.id, b.id ], primaryOfficeId : b.id, version : person.version },
						ownerToken
					);

					expect( res.status ).toBe( 200 );
					expect( res.body.data.version ).toBe( person.version + 1 );
					expect( res.body.data.offices.filter( ( o ) => o.isPrimary )[ 1 ].id ).toBe( b.id );
				} );

				it( "refuses a cross-firm office assignment in the database itself", function(){
					var theirs = call( "/api/v1/offices", "POST", { name : "DB check" }, otherOwnerToken, "#PREFIX#two.test" ).body.data;
					var person = call( "/api/v1/staff", "POST", { firstName : "Db", lastName : "Check" }, ownerToken ).body.data;

					expect( function(){
						queryExecute(
							"INSERT INTO staff_offices ( staff_id, office_id, firm_id, is_primary, created_at ) VALUES ( :s, :o, :f, 0, NOW() )",
							{ s : person.id, o : theirs.id, f : firm.getId() }
						);
					} ).toThrow();
				} );

			} );

			describe( "practising certificates", function(){

				it( "records certificates as history, newest first", function(){
					var person = call( "/api/v1/staff", "POST", { firstName : "Sol", lastName : "Icitor" }, ownerToken ).body.data;

					call( "/api/v1/practising-certificates", "POST", { staffId : person.id, jurisdiction : "NSW", validFrom : "2025-07-01", validTo : "2026-06-30" }, ownerToken );
					var res = call( "/api/v1/practising-certificates", "POST", { staffId : person.id, jurisdiction : "NSW", validFrom : "2026-07-01", validTo : "2027-06-30" }, ownerToken );

					expect( res.status ).toBe( 201 );

					var list = call( "/api/v1/practising-certificates", "GET", { staffId : person.id }, clerkToken );
					expect( list.body.data.len() ).toBe( 2 );
					expect( list.body.data[ 1 ].validFrom ).toBe( "2026-07-01" );

					var shown = call( "/api/v1/staff/" & person.id, "GET", { id : person.id }, ownerToken );
					expect( shown.body.data.certificates.len() ).toBe( 2 );
				} );

				it( "refuses an end before the start", function(){
					var person = call( "/api/v1/staff", "POST", { firstName : "Back", lastName : "Wards" }, ownerToken ).body.data;
					var res    = call( "/api/v1/practising-certificates", "POST", { staffId : person.id, jurisdiction : "NSW", validFrom : "2026-07-01", validTo : "2026-06-30" }, ownerToken );

					expect( res.status ).toBe( 422 );
					expect( res.body.error.fieldErrors ).toHaveKey( "validTo" );
				} );

				it( "refuses a certificate for another firm's staff member", function(){
					var theirs = call( "/api/v1/staff", "POST", { firstName : "Not", lastName : "Yours" }, otherOwnerToken, "#PREFIX#two.test" ).body.data;
					var res    = call( "/api/v1/practising-certificates", "POST", { staffId : theirs.id, jurisdiction : "NSW", validFrom : "2026-07-01", validTo : "2027-06-30" }, ownerToken );

					expect( res.status ).toBe( 422 );
					expect( res.body.error.fieldErrors ).toHaveKey( "staffId" );
				} );

			} );

			it( "removes everything with the firm", function(){
				// The cascade from `firms` is what test teardown relies on. A
				// RESTRICT key between two firm-owned tables would break it.
				var doomed = firms.createFirm( name = "Doomed", slug = PREFIX & "doomed" );
				firms.addDomain( doomed.getId(), "#PREFIX#doomed.test", true );
				var office = getInstance( "OfficeRepository@core" ).insert( doomed.getId(), { name : "Gone" } );
				var person = getInstance( "StaffRepository@core" ).insert( doomed.getId(), { firstName : "Gone", lastName : "Too" } );
				getInstance( "StaffRepository@core" ).replaceOffices( doomed.getId(), person.id, [ office.id ], office.id );

				queryExecute( "DELETE FROM firms WHERE id = :id", { id : doomed.getId() } );

				expect( queryExecute( "SELECT COUNT(*) AS n FROM staff WHERE firm_id = :id", { id : doomed.getId() } ).n ).toBe( 0 );
			} );

		} );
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

	private function cleanup(){
		queryExecute( "DELETE FROM firms WHERE slug LIKE :p", { p : PREFIX & "%" } );
	}

}
