/**
 * The endpoints behind the admin screens: roles, the permission catalogue, a
 * user's roles and the current firm. Each is scoped to the host's firm, and
 * none lets a firm lock itself out.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-admin-";

	function beforeAll(){
		super.beforeAll();
		variables.tokens    = getInstance( "ApiTokenService@core" );
		variables.firms     = getInstance( "FirmService@core" );
		variables.users     = getInstance( "UserService@core" );
		variables.roles     = getInstance( "RoleService@core" );
		variables.changeLog = getInstance( "ChangeLogService@core" );
		cleanup();

		variables.firm  = firms.createFirm( name = "Admin One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Admin Two", slug = PREFIX & "two" );
		firms.addDomain( firm.getId(), "#PREFIX#one.test", true );
		firms.addDomain( other.getId(), "#PREFIX#two.test", true );
		roles.seedDefaultRolesForFirm( firm.getId() );
		roles.seedDefaultRolesForFirm( other.getId() );

		variables.ownerRole      = roles.getRoleBySlugForFirm( "owner", firm.getId() );
		variables.staffRole      = roles.getRoleBySlugForFirm( "staff", firm.getId() );
		variables.otherStaffRole = roles.getRoleBySlugForFirm( "staff", other.getId() );

		variables.owner = users.createUser( firm.getId(), "Owner", "o@#PREFIX#one.test", "demo-password-123" );
		users.assignRole( owner.getId(), ownerRole.getId() );
		variables.staff = users.createUser( firm.getId(), "Staff", "s@#PREFIX#one.test", "demo-password-123" );
		users.assignRole( staff.getId(), staffRole.getId() );

		variables.ownerToken = tokens.issue( firmId = firm.getId(), userId = owner.getId(), name = "Owner token" ).getPlainToken();
		variables.staffToken = tokens.issue( firmId = firm.getId(), userId = staff.getId(), name = "Staff token" ).getPlainToken();
	}

	function afterAll(){
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "The admin API", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			describe( "roles", function(){

				it( "lists only this firm's roles, with their permissions and holders", function(){
					var res = call( "/api/v1/roles", "GET", {}, staffToken );

					expect( res.status ).toBe( 200 );
					var ids = res.body.data.map( ( r ) => r.id );
					expect( ids ).toInclude( ownerRole.getId() );
					expect( ids ).notToInclude( otherStaffRole.getId() );

					var ownerRow = res.body.data.filter( ( r ) => r.slug == "owner" )[ 1 ];
					expect( ownerRow.protected ).toBeTrue();
					expect( ownerRow.permissions ).toInclude( "roles.delete" );
					expect( ownerRow.userCount ).toBeGTE( 1 );
				} );

				it( "answers 404 for another firm's role", function(){
					var res = call( "/api/v1/roles/" & otherStaffRole.getId(), "GET", { id : otherStaffRole.getId() }, ownerToken );

					expect( res.status ).toBe( 404 );
				} );

				it( "creates a role with permissions, and logs it", function(){
					var res = call(
						"/api/v1/roles",
						"POST",
						{ name : "Paralegal", description : "Case support", permissions : [ "users.view", "roles.view" ] },
						ownerToken
					);

					expect( res.status ).toBe( 201 );
					expect( res.body.data.slug ).toBe( "paralegal" );
					expect( res.body.data.permissions ).toInclude( "users.view" );
					expect( changeLog.countForFirm( firm.getId(), "role" ) ).toBeGT( 0 );
				} );

				it( "refuses an unknown permission without leaving a role behind", function(){
					var res = call( "/api/v1/roles", "POST", { name : "Ghost", permissions : [ "not.real" ] }, ownerToken );

					// A bad value in the body is a validation failure, not a missing resource.
					expect( res.status ).toBe( 422 );
					expect( isNull( roles.getRoleBySlugForFirm( "ghost", firm.getId() ) ) ).toBeTrue();
				} );

				it( "replaces a role's permissions on update", function(){
					var role = roles.createRole( firm.getId(), "Clerk" );
					roles.grantPermission( role.getId(), "users.view" );

					var res = call( "/api/v1/roles/" & role.getId(), "PATCH", { id : role.getId(), permissions : [ "firm.view" ] }, ownerToken );

					expect( res.status ).toBe( 200 );
					expect( res.body.data.permissions ).toBe( [ "firm.view" ] );
				} );

				it( "refuses to edit the owner role's permissions", function(){
					var res = call( "/api/v1/roles/" & ownerRole.getId(), "PATCH", { id : ownerRole.getId(), permissions : [ "firm.view" ] }, ownerToken );

					expect( res.status ).toBe( 422 );
					expect( roles.getPermissions( ownerRole.getId() ) ).toInclude( "roles.delete" );
				} );

				it( "refuses to delete the owner role", function(){
					var res = call( "/api/v1/roles/" & ownerRole.getId(), "DELETE", { id : ownerRole.getId() }, ownerToken );

					expect( res.status ).toBe( 409 );
				} );

				it( "deletes another role", function(){
					var role = roles.createRole( firm.getId(), "Temporary" );

					var res = call( "/api/v1/roles/" & role.getId(), "DELETE", { id : role.getId() }, ownerToken );

					expect( res.status ).toBe( 204 );
					expect( isNull( roles.getRoleById( role.getId() ) ) ).toBeTrue();
				} );

				it( "refuses writes to a user without the permission", function(){
					var res = call( "/api/v1/roles", "POST", { name : "Nope" }, staffToken );

					expect( res.status ).toBe( 403 );
				} );

			} );

			describe( "the permission catalogue", function(){

				it( "lists every permission with its group", function(){
					var res = call( "/api/v1/permissions", "GET", {}, staffToken );

					expect( res.status ).toBe( 200 );
					var matches = res.body.data.filter( ( p ) => p.slug == "users.create" );
					expect( matches.len() ).toBe( 1 );
					expect( matches[ 1 ].group ).toBe( "users" );
				} );

			} );

			describe( "a user's roles", function(){

				it( "are shown with the user", function(){
					var res = call( "/api/v1/users/" & staff.getId(), "GET", { id : staff.getId() }, ownerToken );

					expect( res.body.data.roles.map( ( r ) => r.slug ) ).toBe( [ "staff" ] );
				} );

				it( "are set on create", function(){
					var res = call(
						"/api/v1/users",
						"POST",
						{ name : "With Role", email : "withrole@#PREFIX#one.test", password : "demo-password-123", roleIds : [ staffRole.getId() ] },
						ownerToken
					);

					expect( res.status ).toBe( 201 );
					expect( res.body.data.roles.map( ( r ) => r.slug ) ).toBe( [ "staff" ] );
				} );

				it( "refuse another firm's role, and create no user", function(){
					var res = call(
						"/api/v1/users",
						"POST",
						{ name : "Cross", email : "cross@#PREFIX#one.test", password : "demo-password-123", roleIds : [ otherStaffRole.getId() ] },
						ownerToken
					);

					expect( res.status ).toBe( 422 );
					expect( isNull( users.getUserByEmailForFirm( "cross@#PREFIX#one.test", firm.getId() ) ) ).toBeTrue();
				} );

				it( "are replaced on update", function(){
					var user = users.createUser( firm.getId(), "Swap", "swap@#PREFIX#one.test", "demo-password-123" );
					users.assignRole( user.getId(), staffRole.getId() );

					var res = call( "/api/v1/users/" & user.getId(), "PATCH", { id : user.getId(), roleIds : [ ownerRole.getId() ] }, ownerToken );

					expect( res.status ).toBe( 200 );
					expect( res.body.data.roles.map( ( r ) => r.slug ) ).toBe( [ "owner" ] );
				} );

				it( "cannot take the owner role from the firm's last active owner", function(){
					// The spec firm may have gained owners above; this firm has one.
					var solo      = firms.createFirm( name = "Admin Solo", slug = PREFIX & "solo" );
					firms.addDomain( solo.getId(), "#PREFIX#solo.test", true );
					roles.seedDefaultRolesForFirm( solo.getId() );
					var soloOwner = roles.getRoleBySlugForFirm( "owner", solo.getId() );
					var soloStaff = roles.getRoleBySlugForFirm( "staff", solo.getId() );
					var only      = users.createUser( solo.getId(), "Only", "only@#PREFIX#solo.test", "demo-password-123" );
					users.assignRole( only.getId(), soloOwner.getId() );

					expect( function(){
						users.setRoles( only.getId(), [ soloStaff.getId() ] );
					} ).toThrow( type = "Auth.InvalidLastOwner" );

					expect( function(){
						users.deactivateUser( only.getId() );
					} ).toThrow( type = "Auth.InvalidLastOwner" );

					expect( users.getRoles( only.getId() ).map( ( r ) => r.getSlug() ) ).toBe( [ "owner" ] );
				} );

				it( "refuses deactivating your own account", function(){
					var res = call( "/api/v1/users/" & owner.getId(), "PATCH", { id : owner.getId(), status : "inactive" }, ownerToken );

					expect( res.status ).toBe( 422 );
				} );

				it( "refuses a weak password reset with 422, changing nothing", function(){
					var user = users.createUser( firm.getId(), "Weak", "weak@#PREFIX#one.test", "demo-password-123" );

					var res = call( "/api/v1/users/" & user.getId(), "PATCH", { id : user.getId(), name : "Changed", password : "short" }, ownerToken );

					expect( res.status ).toBe( 422 );
					expect( users.getUserById( user.getId() ).getName() ).toBe( "Weak" );
				} );

			} );

			describe( "the firm", function(){

				it( "shows the host's firm with its domains", function(){
					var res = call( "/api/v1/firm", "GET", {}, staffToken );

					expect( res.status ).toBe( 200 );
					expect( res.body.data.id ).toBe( firm.getId() );
					expect( res.body.data.domains[ 1 ].domain ).toBe( "#PREFIX#one.test" );
				} );

				it( "updates name, timezone and locale, and logs it", function(){
					var res = call( "/api/v1/firm", "PATCH", { name : "Admin One LLP", timezone : "Europe/London", locale : "en_GB" }, ownerToken );

					expect( res.status ).toBe( 200 );
					expect( res.body.data.name ).toBe( "Admin One LLP" );
					expect( firms.getFirmById( firm.getId() ).getTimezone() ).toBe( "Europe/London" );
					expect( changeLog.countForFirm( firm.getId(), "firm" ) ).toBe( 1 );
				} );

				it( "refuses an unknown timezone", function(){
					var res = call( "/api/v1/firm", "PATCH", { timezone : "Mars/Olympus" }, ownerToken );

					expect( res.status ).toBe( 422 );
				} );

				it( "needs firm.update to change anything", function(){
					var res = call( "/api/v1/firm", "PATCH", { name : "Hijacked" }, staffToken );

					expect( res.status ).toBe( 403 );
				} );

			} );

			describe( "field errors", function(){

				it( "names every missing field at once", function(){
					var res = call( "/api/v1/users", "POST", {}, ownerToken );

					expect( res.status ).toBe( 422 );
					expect( res.body.error.code ).toBe( "invalid" );
					expect( res.body.error.fieldErrors ).toHaveKey( "name" );
					expect( res.body.error.fieldErrors ).toHaveKey( "email" );
					expect( res.body.error.fieldErrors ).toHaveKey( "password" );
				} );

				it( "puts a service's refusal on the field it is about", function(){
					var res = call(
						"/api/v1/users",
						"POST",
						{ name : "Bad Email", email : "not-an-email", password : "demo-password-123" },
						ownerToken
					);

					expect( res.status ).toBe( 422 );
					expect( res.body.error.fieldErrors ).toHaveKey( "email" );
					expect( res.body.error.fieldErrors ).notToHaveKey( "name" );
				} );

				it( "leaves fieldErrors out of a refusal that is not about a field", function(){
					var res = call( "/api/v1/roles/" & ownerRole.getId(), "DELETE", { id : ownerRole.getId() }, ownerToken );

					expect( res.status ).toBe( 409 );
					expect( res.body.error ).notToHaveKey( "fieldErrors" );
				} );

			} );

			describe( "stale edits", function(){

				it( "returns a version and bumps it on every save", function(){
					var user = users.createUser( firm.getId(), "Versioned", "v@#PREFIX#one.test", "demo-password-123" );

					var first = call( "/api/v1/users/" & user.getId(), "GET", { id : user.getId() }, ownerToken );
					expect( first.body.data.version ).toBe( 1 );

					var saved = call( "/api/v1/users/" & user.getId(), "PATCH", { id : user.getId(), name : "Versioned Two", version : 1 }, ownerToken );
					expect( saved.status ).toBe( 200 );
					expect( saved.body.data.version ).toBe( 2 );
				} );

				it( "refuses a user edit made against an old version, changing nothing", function(){
					var user = users.createUser( firm.getId(), "Original", "stale@#PREFIX#one.test", "demo-password-123" );

					call( "/api/v1/users/" & user.getId(), "PATCH", { id : user.getId(), name : "First Save", version : 1 }, ownerToken );
					var res = call( "/api/v1/users/" & user.getId(), "PATCH", { id : user.getId(), name : "Second Save", version : 1 }, ownerToken );

					expect( res.status ).toBe( 409 );
					expect( res.body.error.code ).toBe( "stale" );
					expect( users.getUserById( user.getId() ).getName() ).toBe( "First Save" );
				} );

				it( "still applies an edit that sends no version", function(){
					var user = users.createUser( firm.getId(), "Unversioned", "nov@#PREFIX#one.test", "demo-password-123" );

					var res = call( "/api/v1/users/" & user.getId(), "PATCH", { id : user.getId(), name : "Changed" }, ownerToken );

					expect( res.status ).toBe( 200 );
				} );

				it( "refuses a version that is not a number", function(){
					var res = call( "/api/v1/users/" & staff.getId(), "PATCH", { id : staff.getId(), name : "X", version : "latest" }, ownerToken );

					expect( res.status ).toBe( 422 );
					expect( res.body.error.fieldErrors ).toHaveKey( "version" );
				} );

				it( "refuses a stale role edit", function(){
					var role = roles.createRole( firm.getId(), "Stale Role" );

					var res = call( "/api/v1/roles/" & role.getId(), "PATCH", { id : role.getId(), name : "Renamed", version : 99 }, ownerToken );

					expect( res.status ).toBe( 409 );
					expect( roles.getRoleById( role.getId() ).getName() ).toBe( "Stale Role" );
				} );

				it( "refuses a stale firm edit", function(){
					var before = firms.getFirmById( firm.getId() ).getName();

					var res = call( "/api/v1/firm", "PATCH", { name : "Overwritten", version : 999 }, ownerToken );

					expect( res.status ).toBe( 409 );
					expect( firms.getFirmById( firm.getId() ).getName() ).toBe( before );
				} );

				it( "lets only one of two saves from the same version win, in the database", function(){
					// Bypasses the handler's early check, to prove the
					// repository's `WHERE version = ?` is the real guarantee.
					var repo  = getInstance( "UserRepository@core" );
					var user  = users.createUser( firm.getId(), "Race", "race@#PREFIX#one.test", "demo-password-123" );
					var copyA = users.getUserById( user.getId() );
					var copyB = users.getUserById( user.getId() );

					repo.update( copyA.setName( "A wins" ) );

					expect( function(){
						repo.update( copyB.setName( "B loses" ) );
					} ).toThrow( "Persistence.Stale" );

					expect( users.getUserById( user.getId() ).getName() ).toBe( "A wins" );
				} );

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
