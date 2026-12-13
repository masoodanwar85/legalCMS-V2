/**
 * Every API write lands in the change log, attributed to its user and token,
 * scoped to its firm. Reads and refused requests record nothing.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-clog-";

	function beforeAll(){
		super.beforeAll();
		variables.tokens    = getInstance( "ApiTokenService@core" );
		variables.firms     = getInstance( "FirmService@core" );
		variables.users     = getInstance( "UserService@core" );
		variables.roles     = getInstance( "RoleService@core" );
		variables.changeLog = getInstance( "ChangeLogService@core" );
		cleanup();

		variables.firm  = firms.createFirm( name = "Clog One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Clog Two", slug = PREFIX & "two" );
		firms.addDomain( firm.getId(), "#PREFIX#one.test", true );
		roles.seedDefaultRolesForFirm( firm.getId() );

		variables.owner = users.createUser( firm.getId(), "Owner", "o@#PREFIX#one.test", "demo-password-123" );
		users.assignRole( owner.getId(), roles.getRoleBySlugForFirm( "owner", firm.getId() ).getId() );
		variables.staff = users.createUser( firm.getId(), "Staff", "s@#PREFIX#one.test", "demo-password-123" );
		users.assignRole( staff.getId(), roles.getRoleBySlugForFirm( "staff", firm.getId() ).getId() );

		variables.ownerToken = tokens.issue( firmId = firm.getId(), userId = owner.getId(), name = "Owner token" );
		variables.staffToken = tokens.issue( firmId = firm.getId(), userId = staff.getId(), name = "Staff token" );
	}

	function afterAll(){
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "The API change log", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			it( "records a user created through the API, with who and which token", function(){
				var before  = changeLog.countForFirm( firm.getId(), "user" );
				var created = call( "/api/v1/users", "POST", { name : "New", email : "new@#PREFIX#one.test", password : "demo-password-123" }, ownerToken.getPlainToken() );

				expect( created.status ).toBe( 201 );
				expect( changeLog.countForFirm( firm.getId(), "user" ) ).toBe( before + 1 );

				var entry = changeLog.getForFirm( firmId = firm.getId(), limit = 1, resourceType = "user", resourceId = created.body.data.id )[ 1 ];

				expect( entry.getAction() ).toBe( "create" );
				expect( entry.getUserId() ).toBe( owner.getId() );
				expect( entry.getTokenId() ).toBe( ownerToken.getId() );
			} );

			it( "keeps the previous value of an update", function(){
				var user = users.createUser( firm.getId(), "Before Name", "rename@#PREFIX#one.test", "demo-password-123" );

				call( "/api/v1/users/" & user.getId(), "PATCH", { id : user.getId(), name : "After Name" }, ownerToken.getPlainToken() );

				var entry = changeLog.getForFirm( firmId = firm.getId(), limit = 1, resourceType = "user", resourceId = user.getId() )[ 1 ];

				expect( entry.getAction() ).toBe( "update" );
				expect( entry.getBeforeJson() ).toInclude( "Before Name" );
				expect( entry.getAfterJson() ).toInclude( "After Name" );
			} );

			it( "records nothing for a read", function(){
				var before = changeLog.countForFirm( firm.getId() );

				call( "/api/v1/users", "GET", {}, ownerToken.getPlainToken() );
				call( "/api/v1/users/" & owner.getId(), "GET", { id : owner.getId() }, ownerToken.getPlainToken() );

				expect( changeLog.countForFirm( firm.getId() ) ).toBe( before );
			} );

			it( "records nothing for a refused request", function(){
				var before = changeLog.countForFirm( firm.getId() );

				var refused = call( "/api/v1/users", "POST", { name : "No", email : "no@#PREFIX#one.test", password : "demo-password-123" }, staffToken.getPlainToken() );

				expect( refused.status ).toBe( 403 );
				expect( changeLog.countForFirm( firm.getId() ) ).toBe( before );
			} );

			it( "is scoped to one firm", function(){
				call( "/api/v1/users", "POST", { name : "Scoped", email : "scoped@#PREFIX#one.test", password : "demo-password-123" }, ownerToken.getPlainToken() );

				expect( changeLog.countForFirm( firm.getId() ) ).toBeGT( 0 );
				expect( changeLog.countForFirm( other.getId() ) ).toBe( 0 );
			} );

			it( "does not fail the request when the log cannot be written", function(){
				// A change that already happened must be reported as having
				// happened, even if recording it failed.
				var broken = changeLog.record(
					firmId       = 0,
					action       = "create",
					resourceType = "user",
					resourceId   = 1
				);

				expect( isNull( broken ) ).toBeTrue();
			} );

		} );
	}

	private struct function call(
		required string uri,
		string method = "GET",
		struct params = {},
		string token  = ""
	){
		setup();

		var headers = { "Host" : "#PREFIX#one.test" };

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
