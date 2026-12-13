/**
 * Sign-in for the Vue app.
 *
 *     POST /api/v1/auth/login    { email, password } -> { user, permissions, token, expiresAt }
 *     POST /api/v1/auth/logout   revokes the presented token
 *     GET  /api/v1/auth/me       { user, permissions, firm }
 *
 * The firm comes from the host, never from the body, so a user of one firm
 * cannot sign in on another firm's address.
 */
component extends="core.models.api.ApiHandler" {

	property name="authentication" inject="AuthenticationService@core";

	variables.publicActions = "login";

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
			if ( e.type == "Auth.InvalidCredentials" ) {
				return fail( event, 401, "invalid_credentials", e.message );
			}
			return failFromException( event, e );
		}

		return respond(
			event = event,
			data  = {
				"user"        : result.user.getMemento(),
				"permissions" : authorization.getPermissionsFor( result.user ),
				"token"       : result.token,
				"expiresAt"   : dateTimeFormat( result.expiresAt, "iso" )
			}
		);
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
				"firm"        : { "name" : prc.currentFirm.getName(), "slug" : prc.currentFirm.getSlug() }
			}
		);
	}

}
