/**
 * Sign out when idle (A03.7): a person's sign-in unused for the firm's limit
 * is refused and revoked; integration tokens are not.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX   = "zzt-idle-";
	variables.PASSWORD = "demo-password-123";
	variables.ONE      = "zzt-idle-one.test";
	variables.TWO      = "zzt-idle-two.test";

	function beforeAll(){
		super.beforeAll();
		variables.firms  = getInstance( "FirmService@core" );
		variables.users  = getInstance( "UserService@core" );
		variables.roles  = getInstance( "RoleService@core" );
		variables.tokens = getInstance( "ApiTokenService@core" );
		cleanup();

		variables.firm  = firms.createFirm( name = "Idle One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Idle Two", slug = PREFIX & "two" );
		firms.addDomain( firm.getId(), ONE, true );
		firms.addDomain( other.getId(), TWO, true );
		roles.seedDefaultRolesForFirm( firm.getId() );
		roles.seedDefaultRolesForFirm( other.getId() );

		variables.owner = users.createUser( firm.getId(), "Owner", "owner@#ONE#", PASSWORD );
		users.assignRole( owner.getId(), roles.getRoleBySlugForFirm( "owner", firm.getId() ).getId() );
		variables.staff = users.createUser( firm.getId(), "Staff", "staff@#ONE#", PASSWORD );
		users.assignRole( staff.getId(), roles.getRoleBySlugForFirm( "staff", firm.getId() ).getId() );
		variables.otherOwner = users.createUser( other.getId(), "Owner", "owner@#TWO#", PASSWORD );
		users.assignRole( otherOwner.getId(), roles.getRoleBySlugForFirm( "owner", other.getId() ).getId() );
	}

	function afterAll(){
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "A sign-in left idle", function(){

			beforeEach( function( currentSpec ){
				setup();
				firms.setSetting( firm.getId(), "security.idle_minutes", "" );
			} );

			it( "works while in use and tells the app the limit", function(){
				var me = call( ONE, "/api/v1/auth/me", "GET", {}, signIn( ONE, "staff@#ONE#" ) );

				expect( me.status ).toBe( 200 );
				expect( me.body.data.idleMinutes ).toBe( 30 );
			} );

			it( "is refused, and revoked, after 30 minutes unused by default", function(){
				var token = signIn( ONE, "staff@#ONE#" );
				ageToken( token, 31 );

				expect( call( ONE, "/api/v1/auth/me", "GET", {}, token ).status ).toBe( 401 );
				expect( revokedAt( token ) ).notToBe( "" );
				// Coming back to it, nothing has reopened it.
				expect( call( ONE, "/api/v1/auth/me", "GET", {}, token ).status ).toBe( 401 );
			} );

			it( "follows the firm's own limit", function(){
				var ownerToken = signIn( ONE, "owner@#ONE#" );
				expect( call( ONE, "/api/v1/security-settings", "PUT", { idleMinutes : 60 }, ownerToken ).status ).toBe( 200 );

				var token = signIn( ONE, "staff@#ONE#" );
				ageToken( token, 31 );
				expect( call( ONE, "/api/v1/auth/me", "GET", {}, token ).status ).toBe( 200 );

				ageToken( token, 61 );
				expect( call( ONE, "/api/v1/auth/me", "GET", {}, token ).status ).toBe( 401 );
			} );

			it( "leaves integration tokens alone", function(){
				var integration = tokens.issue( firmId = firm.getId(), userId = owner.getId(), name = "Integration" ).getPlainToken();
				ageToken( integration, 600 );

				expect( call( ONE, "/api/v1/auth/me", "GET", {}, integration ).status ).toBe( 200 );
			} );

		} );

		describe( "The idle limit setting", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			it( "keeps to its range", function(){
				var ownerToken = signIn( ONE, "owner@#ONE#" );

				for ( var bad in [ 4, 241, "abc", 30.5 ] ) {
					var result = call( ONE, "/api/v1/security-settings", "PUT", { idleMinutes : bad }, ownerToken );
					expect( result.status ).toBe( 422 );
					expect( result.body.error.fieldErrors ).toHaveKey( "idleMinutes" );
				}
			} );

			it( "changes nothing when one of two settings is refused", function(){
				var ownerToken = signIn( ONE, "owner@#ONE#" );
				var before     = call( ONE, "/api/v1/security-settings", "GET", {}, ownerToken ).body.data;
				var result     = call( ONE, "/api/v1/security-settings", "PUT", { requireTwoStep : !before.requireTwoStep, idleMinutes : 999 }, ownerToken );

				expect( result.status ).toBe( 422 );
				expect( call( ONE, "/api/v1/security-settings", "GET", {}, ownerToken ).body.data.requireTwoStep ).toBe( before.requireTwoStep );
			} );

			it( "can be changed only with firm.settings.manage", function(){
				firms.setSetting( firm.getId(), "security.idle_minutes", "30" );

				var result = call( ONE, "/api/v1/security-settings", "PUT", { idleMinutes : 240 }, signIn( ONE, "staff@#ONE#" ) );

				expect( result.status ).toBe( 403 );
				expect( firms.getSetting( firm.getId(), "security.idle_minutes" ) ).toBe( "30" );
			} );

			it( "is one firm's own: firm B's change does not reach firm A", function(){
				firms.setSetting( firm.getId(), "security.idle_minutes", "30" );

				var result = call( TWO, "/api/v1/security-settings", "PUT", { idleMinutes : 5 }, signIn( TWO, "owner@#TWO#" ) );

				expect( result.status ).toBe( 200 );
				expect( firms.getSetting( firm.getId(), "security.idle_minutes" ) ).toBe( "30" );
				expect( call( ONE, "/api/v1/security-settings", "GET", {}, signIn( ONE, "staff@#ONE#" ) ).body.data.idleMinutes ).toBe( 30 );
			} );

			it( "reads an out-of-range stored value as the default", function(){
				firms.setSetting( firm.getId(), "security.idle_minutes", "0" );

				expect( getInstance( "SecuritySettingsService@core" ).getIdleMinutes( firm.getId() ) ).toBe( 30 );
			} );

		} );
	}

	/* ---------------------------------------------------------------------- */

	private function ageToken( required string token, required numeric minutes ){
		queryExecute(
			"UPDATE api_tokens SET last_used_at = :at, created_at = :at WHERE token_hash = :h",
			{
				at : { value : dateAdd( "n", -arguments.minutes, now() ), cfsqltype : "cf_sql_timestamp" },
				h  : tokens.hashToken( arguments.token )
			}
		);
	}

	private string function revokedAt( required string token ){
		return queryExecute( "SELECT revoked_at FROM api_tokens WHERE token_hash = :h", { h : tokens.hashToken( arguments.token ) } ).revoked_at;
	}

	private string function signIn( required string host, required string email ){
		return call( arguments.host, "/api/v1/auth/login", "POST", { email : arguments.email, password : PASSWORD } ).body.data.token;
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
