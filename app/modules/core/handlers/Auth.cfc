/**
 * Sign-in for the Vue app.
 *
 *     POST /api/v1/auth/login              { email, password }
 *          -> { user, permissions, token, expiresAt }
 *          or { twoStep: "two_step"|"setup", challenge, expiresAt } when a second step is needed
 *     POST /api/v1/auth/two-step           { challenge, code | recoveryCode } -> as a sign-in
 *     POST /api/v1/auth/two-step/setup     { challenge } -> { secret, uri }   (firm requires two-step)
 *     POST /api/v1/auth/two-step/confirm   { challenge, code } -> as a sign-in, plus recoveryCodes
 *     POST /api/v1/auth/logout             revokes the presented token
 *     GET  /api/v1/auth/me                 { user, permissions, firm, idleMinutes }
 *
 * The firm comes from the host, never from the body, so a user of one firm
 * cannot sign in on another firm's address. A challenge is bound to its firm
 * the same way.
 */
component extends="core.models.api.ApiHandler" {

	property name="authentication" inject="AuthenticationService@core";
	property name="security"       inject="SecuritySettingsService@core";

	variables.publicActions = "login,twoStep,twoStepSetup,twoStepConfirm";

	// Any valid token may ask who it belongs to, or end itself. Declared
	// explicitly: an undeclared action is still refused.
	variables.permissions = { "me" : "$authenticated", "logout" : "$authenticated" };

	function login( event, rc, prc ){
		if ( !structKeyExists( rc, "email" ) || !structKeyExists( rc, "password" ) ) {
			return fail( event, 422, "invalid", "Email and password are required." );
		}

		try {
			var result = authentication.signIn( rc.email, rc.password );
		} catch ( any e ) {
			return failSignIn( event, e );
		}

		if ( structKeyExists( result, "twoStep" ) ) {
			return respond(
				event = event,
				data  = {
					"twoStep"   : result.twoStep,
					"challenge" : result.challenge,
					"expiresAt" : dateTimeFormat( result.expiresAt, "iso" )
				}
			);
		}

		return respondSignedIn( event, result );
	}

	function twoStep( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "challenge" ] ) ) {
			return;
		}

		try {
			var result = authentication.completeTwoStep(
				challenge    = textOf( rc, "challenge" ),
				code         = textOf( rc, "code" ),
				recoveryCode = textOf( rc, "recoveryCode" )
			);
		} catch ( any e ) {
			return failSignIn( event, e );
		}

		return respondSignedIn( event, result );
	}

	function twoStepSetup( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "challenge" ] ) ) {
			return;
		}

		try {
			var result = authentication.beginRequiredSetup( textOf( rc, "challenge" ) );
		} catch ( any e ) {
			return failSignIn( event, e );
		}

		return respond( event = event, data = result );
	}

	function twoStepConfirm( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "challenge", "code" ] ) ) {
			return;
		}

		try {
			var result = authentication.confirmRequiredSetup( textOf( rc, "challenge" ), textOf( rc, "code" ) );
		} catch ( any e ) {
			return failSignIn( event, e );
		}

		prc.currentUser = result.user;
		recordChange( prc, "update", "user_two_step", result.user.getId(), { "enabled" : false }, { "enabled" : true } );

		return respondSignedIn( event, result );
	}

	function logout( event, rc, prc ){
		authentication.signOut( prc.currentToken );
		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	function me( event, rc, prc ){
		return respond(
			event = event,
			data  = {
				"user"        : prc.currentUser.getMemento(),
				"permissions" : authorization.getPermissionsFor( prc.currentUser ),
				"firm"        : { "name" : prc.currentFirm.getName(), "slug" : prc.currentFirm.getSlug() },
				// The Vue app warns before this and signs out at it (A03.7).
				"idleMinutes" : javacast( "int", security.getIdleMinutes( prc.currentFirm.getId() ) )
			}
		);
	}

	/* ---------------------------------------------------------------------- */

	private function respondSignedIn( event, required struct result ){
		var data = {
			"user"        : result.user.getMemento(),
			"permissions" : authorization.getPermissionsFor( result.user ),
			"token"       : result.token,
			"expiresAt"   : dateTimeFormat( result.expiresAt, "iso" )
		};

		if ( structKeyExists( result, "recoveryCodes" ) ) {
			data[ "recoveryCodes" ] = result.recoveryCodes;
		}

		return respond( event = event, data = data );
	}

	private function failSignIn( event, required any exception ){
		switch ( arguments.exception.type ) {
			case "Auth.InvalidCredentials":
				return fail( event, 401, "invalid_credentials", arguments.exception.message );
			case "Auth.InvalidChallenge":
				return fail( event, 401, "challenge_expired", arguments.exception.message );
			case "Auth.TwoStepUnavailable":
				return fail( event, 503, "two_step_unavailable", arguments.exception.message );
		}

		return failFromException( event, arguments.exception );
	}

	/** A body field as text; anything that is not a simple value reads as empty. */
	private string function textOf( required struct rc, required string name ){
		return structKeyExists( arguments.rc, arguments.name ) && isSimpleValue( arguments.rc[ arguments.name ] ) ? trim( arguments.rc[ arguments.name ] ) : "";
	}

}
