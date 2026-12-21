/**
 * Sign-in for the Vue app.
 *
 *     POST /api/v1/auth/login              { email, password }
 *          -> { user, permissions, token, expiresAt }
 *          or { twoStep: "two_step"|"setup", challenge, expiresAt } when a second step is needed
 *     POST /api/v1/auth/two-step           { challenge, code | recoveryCode } -> as a sign-in
 *     POST /api/v1/auth/two-step/setup     { challenge } -> { secret, uri }   (firm requires two-step)
 *     POST /api/v1/auth/two-step/confirm   { challenge, code } -> as a sign-in, plus recoveryCodes
 *     POST /api/v1/auth/forgot-password    { email } -> the same answer whether or not it is known
 *     POST /api/v1/auth/reset-password     { token, password } -> sets it, ends every sign-in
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
	property name="resets"         inject="PasswordResetService@core";
	property name="coreSettings"   inject="coldbox:moduleSettings:core";
	property name="clientAddress"  inject="ClientAddress@core";

	variables.publicActions = "login,twoStep,twoStepSetup,twoStepConfirm,forgotPassword,resetPassword";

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

	function forgotPassword( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "email" ] ) ) {
			return;
		}

		try {
			resets.requestReset(
				email     = textOf( rc, "email" ),
				linkBase  = linkBase( event ),
				clientKey = clientAddress.resolve( cgi.remote_addr ?: "", forwardedFor( event ) )
			);
		} catch ( any e ) {
			if ( e.type == "Auth.TooManyRequests" ) {
				return fail( event, 429, "too_many_requests", e.message );
			}
			return failFromException( event, e );
		}

		return respond(
			event = event,
			data  = { "message" : "If that email belongs to someone here, a link to reset the password is on its way. It works for an hour." }
		);
	}

	function resetPassword( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "token", "password" ] ) ) {
			return;
		}

		var newPassword = isSimpleValue( rc.password ) ? rc.password : "";

		try {
			var user = resets.resetWithLink( textOf( rc, "token" ), newPassword );
		} catch ( any e ) {
			if ( e.type == "Auth.InvalidResetLink" ) {
				return fail( event, 422, "invalid_link", e.message );
			}
			return failFromException( event, e );
		}

		prc.currentUser = user;
		// No password in the log, only that it was reset and how.
		recordChange( prc, "update", "user", user.getId(), {}, { "password" : "reset by email link" } );

		return respond( event = event, data = { "message" : "Your password has been changed. Sign in with it now." } );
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
			case "Auth.TooManyRequests":
				return fail( event, 429, "too_many_requests", arguments.exception.message );
		}

		return failFromException( event, arguments.exception );
	}

	/**
	 * Where a link in an email points: the firm's own address this request
	 * came in on. The host has already resolved to this firm, so a forged
	 * Host header cannot send the link to someone else's site.
	 */
	private string function linkBase( event ){
		var mail   = structKeyExists( coreSettings, "mail" ) ? coreSettings.mail : {};
		var scheme = structKeyExists( mail, "linkScheme" ) ? mail.linkScheme : "";

		if ( !listFind( "http,https", scheme ) ) {
			scheme = "https";
		}

		// Default "" and fall back after, as TenantResolver does: a default
		// argument that differs stops a test request's mocked header matching.
		var host = event.getHTTPHeader( "Host", "" );

		if ( !len( host ) ) {
			host = cgi.http_host ?: "";
		}

		return scheme & "://" & host;
	}

	/**
	 * Every X-Forwarded-For line, joined in order. Some balancers (HAProxy's
	 * `option forwardfor`) add their own line rather than appending, and
	 * `getHTTPHeader` returns only the first, which is the visitor's to forge.
	 */
	private string function forwardedFor( event ){
		var lines = [];
		var found = getPageContext().getRequest().getHeaders( "X-Forwarded-For" );

		while ( !isNull( found ) && found.hasMoreElements() ) {
			lines.append( found.nextElement() );
		}

		return lines.len() ? lines.toList( "," ) : event.getHTTPHeader( "X-Forwarded-For", "" );
	}

	/** A body field as text; anything that is not a simple value reads as empty. */
	private string function textOf( required struct rc, required string name ){
		return structKeyExists( arguments.rc, arguments.name ) && isSimpleValue( arguments.rc[ arguments.name ] ) ? trim( arguments.rc[ arguments.name ] ) : "";
	}

}
