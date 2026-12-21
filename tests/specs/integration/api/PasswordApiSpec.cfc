/**
 * Forgot password and changing your own password (A03.8).
 *
 * The mail service is replaced with a mock for the run, so the link can be
 * read from the message that would have been sent.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX   = "zzt-pw-";
	variables.PASSWORD = "demo-password-123";
	variables.ONE      = "zzt-pw-one.test";
	variables.TWO      = "zzt-pw-two.test";

	function beforeAll(){
		super.beforeAll();
		variables.firms  = getInstance( "FirmService@core" );
		variables.users  = getInstance( "UserService@core" );
		variables.roles  = getInstance( "RoleService@core" );
		variables.tokens = getInstance( "ApiTokenService@core" );
		variables.cache  = getInstance( "cachebox:default" );
		cleanup();

		variables.firm  = firms.createFirm( name = "Pw One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Pw Two", slug = PREFIX & "two" );
		firms.addDomain( firm.getId(), ONE, true );
		firms.addDomain( other.getId(), TWO, true );
		roles.seedDefaultRolesForFirm( firm.getId() );
		roles.seedDefaultRolesForFirm( other.getId() );

		variables.resetService = prepareMock( getInstance( "PasswordResetService@core" ) );
	}

	function afterAll(){
		resetService.$property( propertyName = "mail", mock = getInstance( "MailService@core" ) );
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "Forgot password", function(){

			beforeEach( function( currentSpec ){
				setup();
				cache.clearByKeySnippet( keySnippet = "pwreset:", regex = false, async = false );
				variables.mailMock = createEmptyMock( "core.models.mail.MailService" ).$( "send", "sent" );
				resetService.$property( propertyName = "mail", mock = mailMock );
			} );

			it( "answers the same for a known and an unknown address, and mails only the known one", function(){
				var user    = makeUser( firm, "known" );
				var known   = call( ONE, "/api/v1/auth/forgot-password", "POST", { email : user.getEmail() } );
				var unknown = call( ONE, "/api/v1/auth/forgot-password", "POST", { email : "nobody@#ONE#" } );

				expect( known.status ).toBe( 200 );
				expect( known.body ).toBe( unknown.body );
				expect( mailMock.$count( "send" ) ).toBe( 1 );
				expect( mailMock.$callLog().send[ 1 ].to ).toBe( user.getEmail() );
			} );

			it( "stores only a hash of the link's token", function(){
				var user  = makeUser( firm, "hashed" );
				var token = requestLink( ONE, user.getEmail() );
				var rows  = queryExecute( "SELECT token_hash FROM password_resets WHERE user_id = :id", { id : user.getId() } );

				expect( token ).toStartWith( "lcmr_" );
				expect( rows.recordCount ).toBe( 1 );
				expect( rows.token_hash ).notToInclude( token );
			} );

			it( "sets the password, ends every sign-in, and works once", function(){
				var user    = makeUser( firm, "resetme" );
				var session = signIn( ONE, user.getEmail(), PASSWORD );
				var token   = requestLink( ONE, user.getEmail() );

				var done = call( ONE, "/api/v1/auth/reset-password", "POST", { token : token, password : "a-brand-new-password" } );

				expect( done.status ).toBe( 200 );
				expect( call( ONE, "/api/v1/auth/me", "GET", {}, session ).status ).toBe( 401 );
				expect( len( signIn( ONE, user.getEmail(), "a-brand-new-password" ) ) ).toBeGT( 0 );
				expect( signIn( ONE, user.getEmail(), PASSWORD ) ).toBe( "" );

				var again = call( ONE, "/api/v1/auth/reset-password", "POST", { token : token, password : "another-new-password" } );
				expect( again.status ).toBe( 422 );
				expect( again.body.error.code ).toBe( "invalid_link" );
			} );

			it( "refuses a weak password without spending the link", function(){
				var user  = makeUser( firm, "weak" );
				var token = requestLink( ONE, user.getEmail() );

				expect( call( ONE, "/api/v1/auth/reset-password", "POST", { token : token, password : "short" } ).status ).toBe( 422 );
				expect( call( ONE, "/api/v1/auth/reset-password", "POST", { token : token, password : "long-enough-password" } ).status ).toBe( 200 );
			} );

			it( "refuses a link older than an hour", function(){
				var user  = makeUser( firm, "expired" );
				var token = requestLink( ONE, user.getEmail() );

				queryExecute(
					"UPDATE password_resets SET expires_at = :t WHERE user_id = :id",
					{ t : { value : dateAdd( "n", -1, now() ), cfsqltype : "cf_sql_timestamp" }, id : user.getId() }
				);

				expect( call( ONE, "/api/v1/auth/reset-password", "POST", { token : token, password : "long-enough-password" } ).status ).toBe( 422 );
				expect( signIn( ONE, user.getEmail(), PASSWORD ) ).notToBe( "" );
			} );

			it( "will not use firm A's link on firm B's address", function(){
				var user  = makeUser( firm, "crossfirm" );
				var token = requestLink( ONE, user.getEmail() );

				var result = call( TWO, "/api/v1/auth/reset-password", "POST", { token : token, password : "long-enough-password" } );

				expect( result.status ).toBe( 422 );
				expect( signIn( ONE, user.getEmail(), PASSWORD ) ).notToBe( "" );
			} );

			it( "does not mail firm A's user when asked on firm B's address", function(){
				var user = makeUser( firm, "otherhost" );

				call( TWO, "/api/v1/auth/forgot-password", "POST", { email : user.getEmail() } );

				expect( mailMock.$count( "send" ) ).toBe( 0 );
			} );

			it( "points the link at the firm's own address", function(){
				var user = makeUser( firm, "linkhost" );

				call( ONE, "/api/v1/auth/forgot-password", "POST", { email : user.getEmail() } );

				expect( mailMock.$callLog().send[ 1 ].body ).toInclude( "://#ONE#/reset-password?token=lcmr_" );
			} );

			it( "sends at most three links an hour to one person", function(){
				var user = makeUser( firm, "limited" );

				for ( var i = 1; i <= 4; i++ ) {
					expect( call( ONE, "/api/v1/auth/forgot-password", "POST", { email : user.getEmail() } ).status ).toBe( 200 );
				}

				expect( mailMock.$count( "send" ) ).toBe( 3 );
			} );

			it( "slows down a client that asks too often", function(){
				for ( var i = 1; i <= 10; i++ ) {
					call( ONE, "/api/v1/auth/forgot-password", "POST", { email : "x#i#@#ONE#" } );
				}

				expect( call( ONE, "/api/v1/auth/forgot-password", "POST", { email : "x11@#ONE#" } ).status ).toBe( 429 );
			} );

		} );

		describe( "Changing your own password", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			it( "needs the current password", function(){
				var user  = makeUser( firm, "changewrong" );
				var token = signIn( ONE, user.getEmail(), PASSWORD );

				var result = call( ONE, "/api/v1/profile/password", "POST", { currentPassword : "not-the-password", newPassword : "a-brand-new-password" }, token );

				expect( result.status ).toBe( 422 );
				expect( result.body.error.fieldErrors ).toHaveKey( "currentPassword" );
				expect( signIn( ONE, user.getEmail(), PASSWORD ) ).notToBe( "" );
			} );

			it( "applies the password rules", function(){
				var user  = makeUser( firm, "changeweak" );
				var token = signIn( ONE, user.getEmail(), PASSWORD );

				var result = call( ONE, "/api/v1/profile/password", "POST", { currentPassword : PASSWORD, newPassword : "short" }, token );

				expect( result.status ).toBe( 422 );
				expect( result.body.error.fieldErrors ).toHaveKey( "newPassword" );
			} );

			it( "changes it and ends the other sign-ins only", function(){
				var user        = makeUser( firm, "change" );
				var here        = signIn( ONE, user.getEmail(), PASSWORD );
				var elsewhere   = signIn( ONE, user.getEmail(), PASSWORD );
				var integration = tokens.issue( firmId = firm.getId(), userId = user.getId(), name = "Integration" ).getPlainToken();

				var result = call( ONE, "/api/v1/profile/password", "POST", { currentPassword : PASSWORD, newPassword : "a-brand-new-password" }, here );

				expect( result.status ).toBe( 200 );
				expect( call( ONE, "/api/v1/auth/me", "GET", {}, here ).status ).toBe( 200 );
				expect( call( ONE, "/api/v1/auth/me", "GET", {}, elsewhere ).status ).toBe( 401 );
				expect( call( ONE, "/api/v1/auth/me", "GET", {}, integration ).status ).toBe( 200 );
				expect( signIn( ONE, user.getEmail(), "a-brand-new-password" ) ).notToBe( "" );
				expect(
					queryExecute(
						"SELECT after_json FROM api_change_log WHERE firm_id = :f AND resource_type = 'user' AND resource_id = :id",
						{ f : firm.getId(), id : user.getId() }
					).after_json
				).notToInclude( "a-brand-new-password" );
			} );

			it( "needs a sign-in", function(){
				expect( call( ONE, "/api/v1/profile/password", "POST", { currentPassword : PASSWORD, newPassword : "a-brand-new-password" } ).status ).toBe( 401 );
			} );

		} );
	}

	/* ---------------------------------------------------------------------- */

	private function makeUser( required any inFirm, required string name ){
		var host = arguments.inFirm.getId() == firm.getId() ? ONE : TWO;
		var user = users.createUser( arguments.inFirm.getId(), arguments.name, "#arguments.name#@#host#", PASSWORD );

		users.assignRole( user.getId(), roles.getRoleBySlugForFirm( "staff", arguments.inFirm.getId() ).getId() );

		return user;
	}

	/** Ask for a link and read its token from the mail that would have gone. */
	private string function requestLink( required string host, required string email ){
		call( arguments.host, "/api/v1/auth/forgot-password", "POST", { email : arguments.email } );

		var sent = mailMock.$callLog().send;
		var body = sent[ sent.len() ].body;

		return reMatch( "lcmr_[a-f0-9]{64}", body )[ 1 ];
	}

	/** @return the token, or "" when refused. */
	private string function signIn( required string host, required string email, required string password ){
		var result = call( arguments.host, "/api/v1/auth/login", "POST", { email : arguments.email, password : arguments.password } );

		return result.status == 200 ? result.body.data.token : "";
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
