/**
 * Two-step sign-in (A03.6) through the API: turning it on, signing in with a
 * code or a recovery code, a firm that requires it, and an admin's reset.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX   = "zzt-twostep-";
	variables.PASSWORD = "demo-password-123";
	variables.ONE      = "zzt-twostep-one.test";
	variables.TWO      = "zzt-twostep-two.test";

	function beforeAll(){
		super.beforeAll();
		variables.firms    = getInstance( "FirmService@core" );
		variables.users    = getInstance( "UserService@core" );
		variables.roles    = getInstance( "RoleService@core" );
		variables.totp     = getInstance( "TotpService@core" );
		variables.settings = getInstance( "coldbox:moduleSettings:core" );
		variables.savedKey = structKeyExists( settings, "twoStepKey" ) ? settings.twoStepKey : "";
		settings.twoStepKey = toBase64( repeatString( "t", 32 ) );
		cleanup();

		variables.firm  = firms.createFirm( name = "Two One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Two Two", slug = PREFIX & "two" );
		firms.addDomain( firm.getId(), ONE, true );
		firms.addDomain( other.getId(), TWO, true );
		roles.seedDefaultRolesForFirm( firm.getId() );
		roles.seedDefaultRolesForFirm( other.getId() );

		variables.owner      = makeUser( firm, "owner", "owner" );
		variables.staff      = makeUser( firm, "staff", "staff" );
		variables.otherOwner = makeUser( other, "owner", "owner2" );

		// Can manage users but is not an owner.
		var adminRole = roles.createRole( firm.getId(), "User admin" );
		roles.grantPermissions( adminRole.getId(), [ "users.view", "users.update" ] );
		variables.admin = users.createUser( firm.getId(), "admin", "admin@#ONE#", PASSWORD );
		users.assignRole( admin.getId(), adminRole.getId() );
	}

	function afterAll(){
		settings.twoStepKey = savedKey;
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "Turning two-step on from the profile", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			it( "needs a right code before it is on, then gives ten recovery codes", function(){
				var user  = makeUser( firm, "staff", "turnon" );
				var token = signIn( ONE, user.getEmail() ).token;
				var begun = call( ONE, "/api/v1/profile/two-step/setup", "POST", {}, token );

				expect( begun.status ).toBe( 200 );
				expect( begun.body.data.uri ).toStartWith( "otpauth://totp/" );
				expect( call( ONE, "/api/v1/profile", "GET", {}, token ).body.data.twoStep.enabled ).toBeFalse();

				var wrong = call( ONE, "/api/v1/profile/two-step/confirm", "POST", { code : "000000" }, token );
				expect( wrong.status ).toBe( 422 );
				expect( call( ONE, "/api/v1/profile", "GET", {}, token ).body.data.twoStep.enabled ).toBeFalse();

				var done = call( ONE, "/api/v1/profile/two-step/confirm", "POST", { code : codeFor( begun.body.data.secret, -1 ) }, token );
				expect( done.status ).toBe( 200 );
				expect( done.body.data.recoveryCodes ).toHaveLength( 10 );

				var profile = call( ONE, "/api/v1/profile", "GET", {}, token ).body.data.twoStep;
				expect( profile.enabled ).toBeTrue();
				expect( profile.recoveryCodesLeft ).toBe( 10 );
			} );

			it( "stores the secret encrypted and the recovery codes hashed", function(){
				var user  = makeUser( firm, "staff", "stored" );
				var setup = turnOn( user );
				var row   = queryExecute( "SELECT secret_encrypted FROM user_two_step WHERE user_id = :id", { id : user.getId() } );
				var codes = queryExecute( "SELECT code_hash FROM user_recovery_codes WHERE user_id = :id", { id : user.getId() } );

				expect( row.secret_encrypted ).notToInclude( setup.secret );
				expect( codes.recordCount ).toBe( 10 );
				expect( valueList( codes.code_hash ) ).notToInclude( replace( setup.recoveryCodes[ 1 ], "-", "", "all" ) );
			} );

			it( "refuses to start when the server has no encryption key", function(){
				var user  = makeUser( firm, "staff", "nokey" );
				var token = signIn( ONE, user.getEmail() ).token;

				settings.twoStepKey = "";
				try {
					var result = call( ONE, "/api/v1/profile/two-step/setup", "POST", {}, token );
				} finally {
					settings.twoStepKey = toBase64( repeatString( "t", 32 ) );
				}

				expect( result.status ).toBe( 503 );
				expect( queryExecute( "SELECT 1 FROM user_two_step WHERE user_id = :id", { id : user.getId() } ).recordCount ).toBe( 0 );
			} );

			it( "turns off only with the password", function(){
				var user  = makeUser( firm, "staff", "turnoff" );
				turnOn( user );
				var token = signInWithCode( user ).token;

				expect( call( ONE, "/api/v1/profile/two-step/disable", "POST", { password : "wrong-password-123" }, token ).status ).toBe( 422 );
				expect( call( ONE, "/api/v1/profile/two-step/disable", "POST", { password : PASSWORD }, token ).status ).toBe( 200 );
				expect( signIn( ONE, user.getEmail() ) ).toHaveKey( "token" );
			} );

		} );

		describe( "Signing in with two-step on", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			it( "gives a challenge, not a token, after the password", function(){
				var user = makeUser( firm, "staff", "challenge" );
				turnOn( user );

				var first = signIn( ONE, user.getEmail() );

				expect( first.twoStep ).toBe( "two_step" );
				expect( first ).notToHaveKey( "token" );
				// The challenge opens nothing else.
				expect( call( ONE, "/api/v1/auth/me", "GET", {}, first.challenge ).status ).toBe( 401 );
			} );

			it( "accepts the right code once, and refuses it again", function(){
				var user  = makeUser( firm, "staff", "replay" );
				var setup = turnOn( user );
				var code  = codeFor( setup.secret, 0 );

				var ok = call( ONE, "/api/v1/auth/two-step", "POST", { challenge : signIn( ONE, user.getEmail() ).challenge, code : code } );
				expect( ok.status ).toBe( 200 );
				expect( ok.body.data.token ).toStartWith( "lcms_" );

				var again = call( ONE, "/api/v1/auth/two-step", "POST", { challenge : signIn( ONE, user.getEmail() ).challenge, code : code } );
				expect( again.status ).toBe( 401 );
				expect( again.body ).notToHaveKey( "data" );
			} );

			it( "spends a challenge on success", function(){
				var user      = makeUser( firm, "staff", "spent" );
				var setup     = turnOn( user );
				var challenge = signIn( ONE, user.getEmail() ).challenge;

				expect( call( ONE, "/api/v1/auth/two-step", "POST", { challenge : challenge, code : codeFor( setup.secret, 0 ) } ).status ).toBe( 200 );
				expect( call( ONE, "/api/v1/auth/two-step", "POST", { challenge : challenge, code : codeFor( setup.secret, 1 ) } ).status ).toBe( 401 );
			} );

			it( "takes a recovery code once", function(){
				var user      = makeUser( firm, "staff", "recovery" );
				var setup     = turnOn( user );
				var recovery  = lCase( setup.recoveryCodes[ 3 ] );

				expect( call( ONE, "/api/v1/auth/two-step", "POST", { challenge : signIn( ONE, user.getEmail() ).challenge, recoveryCode : recovery } ).status ).toBe( 200 );
				expect( call( ONE, "/api/v1/auth/two-step", "POST", { challenge : signIn( ONE, user.getEmail() ).challenge, recoveryCode : recovery } ).status ).toBe( 401 );
			} );

			it( "ends the challenge after five wrong codes", function(){
				var user      = makeUser( firm, "staff", "limit" );
				var setup     = turnOn( user );
				var challenge = signIn( ONE, user.getEmail() ).challenge;

				for ( var i = 1; i <= 4; i++ ) {
					expect( call( ONE, "/api/v1/auth/two-step", "POST", { challenge : challenge, code : "000000" } ).status ).toBe( 401 );
				}

				// Four wrong codes still leave the fifth try.
				expect( queryExecute( "SELECT used_at FROM auth_challenges WHERE user_id = :u", { u : user.getId() } ).used_at ).toBe( "" );
				expect( call( ONE, "/api/v1/auth/two-step", "POST", { challenge : challenge, code : "000000" } ).status ).toBe( 401 );

				var late = call( ONE, "/api/v1/auth/two-step", "POST", { challenge : challenge, code : codeFor( setup.secret, 0 ) } );
				expect( late.status ).toBe( 401 );
				expect( late.body.error.code ).toBe( "challenge_expired" );
			} );

			it( "stops giving challenges after ten wrong codes in half an hour, across sign-ins", function(){
				var user  = makeUser( firm, "staff", "guesser" );
				var setup = turnOn( user );

				for ( var round = 1; round <= 2; round++ ) {
					var challenge = signIn( ONE, user.getEmail() ).challenge;

					for ( var i = 1; i <= 5; i++ ) {
						call( ONE, "/api/v1/auth/two-step", "POST", { challenge : challenge, code : "000000" } );
					}
				}

				var refused = call( ONE, "/api/v1/auth/login", "POST", { email : user.getEmail(), password : PASSWORD } );

				expect( refused.status ).toBe( 429 );
				expect( refused.body ).notToHaveKey( "data" );
				expect(
					queryExecute( "SELECT COUNT(*) AS n FROM auth_challenges WHERE user_id = :u", { u : user.getId() } ).n
				).toBe( 2 );

				// Someone else is not held up by it.
				var bystander = makeUser( firm, "staff", "bystander" );
				turnOn( bystander );
				expect( signIn( ONE, bystander.getEmail() ).twoStep ).toBe( "two_step" );
			} );

			it( "will not take firm A's challenge on firm B's host", function(){
				var user      = makeUser( firm, "staff", "crossfirm" );
				var setup     = turnOn( user );
				var challenge = signIn( ONE, user.getEmail() ).challenge;

				var result = call( TWO, "/api/v1/auth/two-step", "POST", { challenge : challenge, code : codeFor( setup.secret, 0 ) } );

				expect( result.status ).toBe( 401 );
				expect( result.body ).notToHaveKey( "data" );
				// And it still works where it belongs: nothing was spent.
				expect( call( ONE, "/api/v1/auth/two-step", "POST", { challenge : challenge, code : codeFor( setup.secret, 0 ) } ).status ).toBe( 200 );
			} );

		} );

		describe( "A firm that requires two-step", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			it( "can be required only by someone with firm.settings.manage", function(){
				var staffToken = signIn( ONE, staff.getEmail() ).token;
				var refused    = call( ONE, "/api/v1/security-settings", "PUT", { requireTwoStep : true }, staffToken );

				expect( refused.status ).toBe( 403 );
				expect( getInstance( "TwoStepService@core" ).isRequired( firm.getId() ) ).toBeFalse();
			} );

			it( "makes a user without it set it up before they get a token", function(){
				var user     = makeUser( other, "staff", "forced" );
				var ownerTok = signIn( TWO, otherOwner.getEmail() ).token;

				expect( call( TWO, "/api/v1/security-settings", "PUT", { requireTwoStep : true }, ownerTok ).status ).toBe( 200 );
				// Firm A is not affected.
				expect( call( ONE, "/api/v1/security-settings", "GET", {}, signIn( ONE, staff.getEmail() ).token ).body.data.requireTwoStep ).toBeFalse();

				var first = signIn( TWO, user.getEmail() );
				expect( first.twoStep ).toBe( "setup" );
				expect( first ).notToHaveKey( "token" );

				// A setup challenge is not a two-step one.
				expect( call( TWO, "/api/v1/auth/two-step", "POST", { challenge : first.challenge, code : "123456" } ).status ).toBe( 401 );

				var begun = call( TWO, "/api/v1/auth/two-step/setup", "POST", { challenge : first.challenge } );
				expect( begun.status ).toBe( 200 );

				var done = call( TWO, "/api/v1/auth/two-step/confirm", "POST", { challenge : first.challenge, code : codeFor( begun.body.data.secret, -1 ) } );
				expect( done.status ).toBe( 200 );
				expect( done.body.data.token ).toStartWith( "lcms_" );
				expect( done.body.data.recoveryCodes ).toHaveLength( 10 );

				// The person cannot then turn it off.
				expect( call( TWO, "/api/v1/profile/two-step/disable", "POST", { password : PASSWORD }, done.body.data.token ).status ).toBe( 422 );

				call( TWO, "/api/v1/security-settings", "PUT", { requireTwoStep : false }, ownerTok );
			} );

			it( "leaves integration tokens working", function(){
				var integration = getInstance( "ApiTokenService@core" ).issue( firmId = other.getId(), userId = otherOwner.getId(), name = "Integration" ).getPlainToken();
				var ownerTok    = signIn( TWO, otherOwner.getEmail() ).token;

				call( TWO, "/api/v1/security-settings", "PUT", { requireTwoStep : true }, ownerTok );

				expect( call( TWO, "/api/v1/auth/me", "GET", {}, integration ).status ).toBe( 200 );

				call( TWO, "/api/v1/security-settings", "PUT", { requireTwoStep : false }, ownerTok );
			} );

		} );

		describe( "An admin's reset", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			it( "turns two-step off and is logged", function(){
				var user     = makeUser( firm, "staff", "reset" );
				turnOn( user );
				var ownerTok = signIn( ONE, owner.getEmail() ).token;

				var result = call( ONE, "/api/v1/users/#user.getId()#/reset-two-step", "POST", {}, ownerTok );

				expect( result.status ).toBe( 200 );
				expect( result.body.data.twoStepEnabled ).toBeFalse();
				expect( signIn( ONE, user.getEmail() ) ).toHaveKey( "token" );
				expect(
					queryExecute(
						"SELECT 1 FROM api_change_log WHERE firm_id = :f AND resource_type = 'user' AND resource_id = :id",
						{ f : firm.getId(), id : user.getId() }
					).recordCount
				).toBeGTE( 1 );
			} );

			it( "needs users.update", function(){
				var user = makeUser( firm, "staff", "noreset" );
				turnOn( user );

				var result = call( ONE, "/api/v1/users/#user.getId()#/reset-two-step", "POST", {}, signIn( ONE, staff.getEmail() ).token );

				expect( result.status ).toBe( 403 );
				expect( getInstance( "TwoStepService@core" ).isEnabled( user.getId() ) ).toBeTrue();
			} );

			it( "refuses a non-owner resetting an owner's two-step", function(){
				var target = makeUser( firm, "owner", "ownerkept" );
				turnOn( target );

				var result = call( ONE, "/api/v1/users/#target.getId()#/reset-two-step", "POST", {}, signIn( ONE, admin.getEmail() ).token );

				expect( result.status ).toBe( 403 );
				expect( result.body.error.code ).toBe( "forbidden" );
				expect( getInstance( "TwoStepService@core" ).isEnabled( target.getId() ) ).toBeTrue();
				expect(
					queryExecute(
						"SELECT 1 FROM api_change_log WHERE firm_id = :f AND resource_type = 'user' AND resource_id = :id",
						{ f : firm.getId(), id : target.getId() }
					).recordCount
				).toBe( 0 );
			} );

			it( "lets an owner reset another owner's two-step", function(){
				var target = makeUser( firm, "owner", "ownerreset" );
				turnOn( target );

				var result = call( ONE, "/api/v1/users/#target.getId()#/reset-two-step", "POST", {}, signIn( ONE, owner.getEmail() ).token );

				expect( result.status ).toBe( 200 );
				expect( getInstance( "TwoStepService@core" ).isEnabled( target.getId() ) ).toBeFalse();
			} );

			it( "lets a non-owner with users.update reset a non-owner", function(){
				var target = makeUser( firm, "staff", "staffreset" );
				turnOn( target );

				var result = call( ONE, "/api/v1/users/#target.getId()#/reset-two-step", "POST", {}, signIn( ONE, admin.getEmail() ).token );

				expect( result.status ).toBe( 200 );
				expect( getInstance( "TwoStepService@core" ).isEnabled( target.getId() ) ).toBeFalse();
			} );

			it( "cannot reach another firm's user", function(){
				var user = makeUser( firm, "staff", "otherreset" );
				turnOn( user );

				var result = call( TWO, "/api/v1/users/#user.getId()#/reset-two-step", "POST", {}, signIn( TWO, otherOwner.getEmail() ).token );

				expect( result.status ).toBe( 404 );
				expect( getInstance( "TwoStepService@core" ).isEnabled( user.getId() ) ).toBeTrue();
			} );

		} );
	}

	/* ---------------------------------------------------------------------- */

	private function makeUser( required any inFirm, required string roleSlug, required string name ){
		var host = arguments.inFirm.getId() == firm.getId() ? ONE : TWO;
		var user = users.createUser( arguments.inFirm.getId(), arguments.name, "#arguments.name#@#host#", PASSWORD );

		users.assignRole( user.getId(), roles.getRoleBySlugForFirm( arguments.roleSlug, arguments.inFirm.getId() ).getId() );

		return user;
	}

	/** Turn two-step on for a firm A user. @return { secret, recoveryCodes } */
	private struct function turnOn( required any user ){
		var token = signIn( ONE, arguments.user.getEmail() ).token;
		var begun = call( ONE, "/api/v1/profile/two-step/setup", "POST", {}, token ).body.data;
		// The step before now, so the codes for now and the next step are still unused.
		var done  = call( ONE, "/api/v1/profile/two-step/confirm", "POST", { code : codeFor( begun.secret, -1 ) }, token ).body.data;

		return { "secret" : begun.secret, "recoveryCodes" : done.recoveryCodes };
	}

	private struct function signInWithCode( required any user ){
		var found = getInstance( "TwoStepRepository@core" ).findSecret( arguments.user.getId() );
		var plain = getInstance( "SecretBox@core" ).open( found.secretEncrypted );

		return call( ONE, "/api/v1/auth/two-step", "POST", { challenge : signIn( ONE, arguments.user.getEmail() ).challenge, code : codeFor( plain, 0 ) } ).body.data;
	}

	private string function codeFor( required string secret, required numeric offset ){
		return totp.codeAt( arguments.secret, totp.stepAt() + arguments.offset );
	}

	private struct function signIn( required string host, required string email ){
		return call( arguments.host, "/api/v1/auth/login", "POST", { email : arguments.email, password : PASSWORD } ).body.data;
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
