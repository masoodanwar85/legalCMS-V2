/**
 * The API request boundary, exercised through real HTTP events against the
 * users resource.
 *
 * The property that matters most is **fail closed**: an action nobody declared
 * a permission for is refused, and another firm's data is indistinguishable
 * from data that does not exist.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-apib-";

	function beforeAll(){
		super.beforeAll();
		variables.tokens = getInstance( "ApiTokenService@core" );
		variables.firms  = getInstance( "FirmService@core" );
		variables.users  = getInstance( "UserService@core" );
		variables.roles  = getInstance( "RoleService@core" );
		cleanup();
		seed();
	}

	function afterAll(){
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "The API boundary", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			describe( "without credentials", function(){

				it( "refuses a protected endpoint with 401", function(){
					var result = call( "/api/v1/users" );

					expect( result.status ).toBe( 401 );
					expect( result.body.error.code ).toBe( "unauthenticated" );
				} );

				it( "says how to authenticate", function(){
					var event = apiRequest( "/api/v1/users" );

					expect( event.getResponseHeaders() ).toHaveKey( "WWW-Authenticate" );
				} );

				it( "still serves the discovery root", function(){
					var result = call( "/api/v1" );

					expect( result.status ).toBe( 200 );
					expect( result.body.data.firm.slug ).toBe( firm.getSlug() );
				} );

				it( "answers 404 on a host that is no firm", function(){
					setup();
					var event = this.request(
						route   = "/api/v1/users",
						headers = { "Host" : "#PREFIX#nobody.test", "Authorization" : "Bearer " & ownerToken }
					);

					expect( event.getStatusCode() ).toBe( 404 );
				} );

			} );

			describe( "with a token", function(){

				it( "serves a collection in the documented envelope", function(){
					var result = call( "/api/v1/users", "GET", {}, ownerToken );

					expect( result.status ).toBe( 200 );
					expect( result.body.data ).toBeArray();
					expect( result.body.meta ).toHaveKey( "total" );
				} );

				it( "sends paging numbers as whole numbers, not 1.0", function(){
					var raw = apiRequest( "/api/v1/users", "GET", {}, ownerToken ).getRenderedContent();

					expect( reFind( """total"":\s*\d+[,}]", raw ) ).toBeGT( 0 );
				} );

				it( "lists only this firm's users", function(){
					var emails = call( "/api/v1/users", "GET", {}, ownerToken ).body.data.map( ( u ) => u.email );

					expect( emails ).toInclude( "o@#PREFIX#one.test" );
					expect( emails ).notToInclude( "x@#PREFIX#two.test" );
				} );

				it( "never exposes a password hash", function(){
					var result = call( "/api/v1/users/" & owner.getId(), "GET", { id : owner.getId() }, ownerToken );

					expect( result.body.data ).notToHaveKey( "passwordHash" );
					expect( serializeJSON( result.body ) ).notToInclude( "$2a$" );
				} );

				it( "answers 404 for another firm's user, exactly as for a missing one", function(){
					var foreign = call( "/api/v1/users/" & outsider.getId(), "GET", { id : outsider.getId() }, ownerToken );
					var missing = call( "/api/v1/users/999999999", "GET", { id : 999999999 }, ownerToken );

					expect( foreign.status ).toBe( 404 );
					expect( foreign.body ).toBe( missing.body );
				} );

				it( "refuses another firm's token on this firm's host", function(){
					var result = call( "/api/v1/users", "GET", {}, outsiderToken );

					expect( result.status ).toBe( 403 );
					expect( result.body.error.code ).toBe( "wrong_firm" );
				} );

			} );

			describe( "permissions", function(){

				it( "refuses a token whose user lacks the permission", function(){
					var result = call(
						"/api/v1/users",
						"POST",
						{ name : "Nope", email : "nope@#PREFIX#one.test", password : "demo-password-123" },
						staffToken
					);

					expect( result.status ).toBe( 403 );
					expect( result.body.error.code ).toBe( "forbidden" );
					expect( isNull( users.getUserByEmailForFirm( "nope@#PREFIX#one.test", firm.getId() ) ) ).toBeTrue();
				} );

				it( "allows what the user may do", function(){
					var result = call( "/api/v1/users", "GET", {}, staffToken );

					expect( result.status ).toBe( 200 );
				} );

				it( "uses the same permissions as the UI, not a parallel API set", function(){
					var declared = createMock( "core.handlers.UsersApi" ).$getProperty( "permissions", "variables" );

					for ( var action in declared ) {
						expect( declared[ action ] ).notToInclude( "api.", "[#action#] must use a resource permission" );
					}
				} );

				it( "fails closed for an action with no declared permission", function(){
					var declared = createMock( "core.models.api.ApiHandler" ).$getProperty( "permissions", "variables" );

					expect( declared ).toBeEmpty();
				} );

			} );

			describe( "the error envelope", function(){

				it( "is the same shape for every failure", function(){
					var refusals = [
						call( "/api/v1/users" ),
						call( "/api/v1/users", "GET", {}, "lcms_nonsense" ),
						call( "/api/v1/users/999999999", "GET", { id : 999999999 }, ownerToken )
					];

					for ( var refusal in refusals ) {
						expect( refusal.body ).toHaveKey( "error" );
						expect( refusal.body.error ).toHaveKey( "code" );
						expect( refusal.body.error ).toHaveKey( "message" );
						expect( refusal.body ).notToHaveKey( "data" );
					}
				} );

				it( "gives one answer for every reason a token is unusable", function(){
					var unknown = call( "/api/v1/users", "GET", {}, tokens.PREFIX & repeatString( "a", 64 ) );

					var revoked = tokens.issue( firmId = firm.getId(), userId = owner.getId(), name = "Rev" );
					tokens.revoke( revoked.getId(), firm.getId() );

					var refused = call( "/api/v1/users", "GET", {}, revoked.getPlainToken() );

					expect( refused.body.error.message ).toBe( unknown.body.error.message );
				} );

			} );

		} );
	}

	/* --------------------------------------------------------------------- */

	/**
	 * Named `apiRequest`, not `request`: `request` is a CFML scope, and a
	 * function of that name in a component cannot be called at all.
	 */
	private function apiRequest(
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

		return this.request(
			route   = arguments.uri,
			params  = arguments.params,
			headers = headers,
			method  = arguments.method
		);
	}

	private struct function call(
		required string uri,
		string method = "GET",
		struct params = {},
		string token  = ""
	){
		var event = apiRequest( argumentCollection = arguments );
		var body  = event.getRenderedContent();

		return {
			"status" : event.getStatusCode(),
			"body"   : isJSON( body ) ? deserializeJSON( body ) : {}
		};
	}

	private function seed(){
		variables.firm  = firms.createFirm( name = "Api B One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Api B Two", slug = PREFIX & "two" );

		firms.addDomain( firm.getId(), "#PREFIX#one.test", true );
		firms.addDomain( other.getId(), "#PREFIX#two.test", true );
		roles.seedDefaultRolesForFirm( firm.getId() );
		roles.seedDefaultRolesForFirm( other.getId() );

		variables.owner = users.createUser( firm.getId(), "Owner", "o@#PREFIX#one.test", "demo-password-123" );
		users.assignRole( owner.getId(), roles.getRoleBySlugForFirm( "owner", firm.getId() ).getId() );

		variables.staff = users.createUser( firm.getId(), "Staff", "s@#PREFIX#one.test", "demo-password-123" );
		users.assignRole( staff.getId(), roles.getRoleBySlugForFirm( "staff", firm.getId() ).getId() );

		variables.outsider = users.createUser( other.getId(), "Outsider", "x@#PREFIX#two.test", "demo-password-123" );
		users.assignRole( outsider.getId(), roles.getRoleBySlugForFirm( "owner", other.getId() ).getId() );

		variables.ownerToken    = tokens.issue( firmId = firm.getId(), userId = owner.getId(), name = "Owner" ).getPlainToken();
		variables.staffToken    = tokens.issue( firmId = firm.getId(), userId = staff.getId(), name = "Staff" ).getPlainToken();
		variables.outsiderToken = tokens.issue( firmId = other.getId(), userId = outsider.getId(), name = "Outsider" ).getPlainToken();
	}

	private function cleanup(){
		queryExecute( "DELETE FROM firms WHERE slug LIKE :p", { p : PREFIX & "%" } );
	}

}
