/**
 * Sign-in for the Vue app: POST /api/v1/auth/login, GET /me, POST /logout.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX   = "zzt-auth-";
	variables.PASSWORD = "demo-password-123";

	function beforeAll(){
		super.beforeAll();
		variables.firms = getInstance( "FirmService@core" );
		variables.users = getInstance( "UserService@core" );
		variables.roles = getInstance( "RoleService@core" );
		cleanup();

		variables.firm  = firms.createFirm( name = "Auth One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Auth Two", slug = PREFIX & "two" );
		firms.addDomain( firm.getId(), "#PREFIX#one.test", true );
		firms.addDomain( other.getId(), "#PREFIX#two.test", true );
		roles.seedDefaultRolesForFirm( firm.getId() );

		variables.owner = users.createUser( firm.getId(), "Owner", "o@#PREFIX#one.test", PASSWORD );
		users.assignRole( owner.getId(), roles.getRoleBySlugForFirm( "owner", firm.getId() ).getId() );
	}

	function afterAll(){
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "Signing in", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			it( "returns a token, the user and their permissions", function(){
				var result = call( "#PREFIX#one.test", "/api/v1/auth/login", "POST", { email : "o@#PREFIX#one.test", password : PASSWORD } );

				expect( result.status ).toBe( 200 );
				expect( result.body.data.token ).toStartWith( "lcms_" );
				expect( result.body.data.user.email ).toBe( "o@#PREFIX#one.test" );
				expect( result.body.data.permissions ).toInclude( "users.view" );
				expect( result.body.data ).toHaveKey( "expiresAt" );
				expect( result.body.data.user ).notToHaveKey( "passwordHash" );
			} );

			it( "is case-insensitive on the email", function(){
				var result = call( "#PREFIX#one.test", "/api/v1/auth/login", "POST", { email : "  O@#uCase( PREFIX )#ONE.TEST ", password : PASSWORD } );

				expect( result.status ).toBe( 200 );
			} );

			it( "gives the same answer for a wrong password and an unknown email", function(){
				var wrong   = call( "#PREFIX#one.test", "/api/v1/auth/login", "POST", { email : "o@#PREFIX#one.test", password : "wrong-password" } );
				var unknown = call( "#PREFIX#one.test", "/api/v1/auth/login", "POST", { email : "nobody@#PREFIX#one.test", password : PASSWORD } );

				expect( wrong.status ).toBe( 401 );
				expect( unknown.status ).toBe( 401 );
				expect( wrong.body ).toBe( unknown.body );
			} );

			it( "will not sign a user in on another firm's host", function(){
				var result = call( "#PREFIX#two.test", "/api/v1/auth/login", "POST", { email : "o@#PREFIX#one.test", password : PASSWORD } );

				expect( result.status ).toBe( 401 );
				expect( result.body ).notToHaveKey( "data" );
			} );

			it( "refuses a deactivated user", function(){
				var gone = users.createUser( firm.getId(), "Gone", "gone@#PREFIX#one.test", PASSWORD );
				users.deactivateUser( gone.getId() );

				var result = call( "#PREFIX#one.test", "/api/v1/auth/login", "POST", { email : "gone@#PREFIX#one.test", password : PASSWORD } );

				expect( result.status ).toBe( 401 );
			} );

			it( "asks for both fields", function(){
				var result = call( "#PREFIX#one.test", "/api/v1/auth/login", "POST", { email : "o@#PREFIX#one.test" } );

				expect( result.status ).toBe( 422 );
			} );

		} );

		describe( "The signed-in token", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			it( "answers /me with the user, permissions and firm", function(){
				var token = signIn();
				var me    = call( "#PREFIX#one.test", "/api/v1/auth/me", "GET", {}, token );

				expect( me.status ).toBe( 200 );
				expect( me.body.data.user.id ).toBe( owner.getId() );
				expect( me.body.data.firm.slug ).toBe( firm.getSlug() );
			} );

			it( "is refused on another firm's host", function(){
				var token = signIn();
				var me    = call( "#PREFIX#two.test", "/api/v1/auth/me", "GET", {}, token );

				expect( me.status ).toBe( 403 );
			} );

			it( "stops working after sign-out", function(){
				var token = signIn();

				var out = call( "#PREFIX#one.test", "/api/v1/auth/logout", "POST", {}, token );
				var me  = call( "#PREFIX#one.test", "/api/v1/auth/me", "GET", {}, token );

				expect( out.status ).toBe( 204 );
				expect( me.status ).toBe( 401 );
			} );

			it( "signing out one session leaves another working", function(){
				var first  = signIn();
				var second = signIn();

				call( "#PREFIX#one.test", "/api/v1/auth/logout", "POST", {}, first );

				expect( call( "#PREFIX#one.test", "/api/v1/auth/me", "GET", {}, second ).status ).toBe( 200 );
			} );

		} );
	}

	private string function signIn(){
		return call( "#PREFIX#one.test", "/api/v1/auth/login", "POST", { email : "o@#PREFIX#one.test", password : PASSWORD } ).body.data.token;
	}

	private struct function call(
		required string host,
		required string uri,
		string method = "GET",
		struct params = {},
		string token  = ""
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
