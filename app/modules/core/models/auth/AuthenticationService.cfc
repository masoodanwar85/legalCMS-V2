/**
 * Signing in and out of the API.
 *
 * LegalCMS has no server-rendered screens, so unlike myCFCMS there is no
 * session: signing in issues an ordinary API token (the same kind
 * `ApiTokenService` issues for integrations) with a short lifetime, and the Vue
 * app presents it as a bearer token. One credential type means one place that
 * decides whether a request is allowed, and revoking a user revokes every way
 * they have of reaching the API.
 *
 * Identity is always scoped to the firm the request resolved to: a user signs
 * in on their own firm's host, and the token is bound to that firm.
 */
component singleton accessors="true" {

	property name="userRepository"  inject="UserRepository@core";
	property name="passwordService" inject="PasswordService@core";
	property name="tenantContext"   inject="TenantContext@core";
	property name="apiTokens"       inject="ApiTokenService@core";
	property name="settings"        inject="coldbox:moduleSettings:core";
	property name="log"             inject="logbox:logger:{this}";

	/**
	 * Check an email and password against the current firm.
	 *
	 * The firm's own user is looked up first, then a platform super admin, so
	 * the platform owner can sign in on any firm's host.
	 *
	 * Every failure raises the same error with the same message. Telling "no
	 * such account" apart from "wrong password" would let anyone discover who
	 * works at a firm.
	 *
	 * @throws Auth.NoTenant           when the host resolved to no firm.
	 * @throws Auth.InvalidCredentials for every authentication failure.
	 */
	core.models.auth.User function verifyCredentials( required string email, required string password ){
		if ( !tenantContext.hasCurrentTenant() ) {
			throw( type = "Auth.NoTenant", message = "Cannot sign in: this host is not a configured firm." );
		}

		var firm         = tenantContext.getCurrentTenant();
		var emailAddress = lCase( trim( arguments.email ) );
		var user         = userRepository.findByEmailForFirm( emailAddress, firm.getId() );

		if ( isNull( user ) ) {
			user = userRepository.findSuperAdminByEmail( emailAddress );
		}

		if ( isNull( user ) || !user.isActive() || !passwordService.verify( arguments.password, user.getPasswordHash() ) ) {
			log.warn( "Failed sign-in for [#emailAddress#] on firm [#firm.getId()#]." );
			throw( type = "Auth.InvalidCredentials", message = "Those credentials are not valid." );
		}

		return user;
	}

	/**
	 * Verify the credentials and issue a sign-in token for the current firm.
	 *
	 * @return { user, token, expiresAt }. `token` is the plain value, returned
	 *         exactly once; only its hash is stored.
	 */
	struct function signIn( required string email, required string password ){
		var user      = verifyCredentials( arguments.email, arguments.password );
		var firmId    = tenantContext.getCurrentTenantId();
		var expiresAt = dateAdd( "n", sessionMinutes(), now() );

		var token = apiTokens.issue(
			firmId    = firmId,
			userId    = user.getId(),
			name      = "Web sign-in",
			expiresAt = expiresAt
		);

		log.info( "User [#user.getId()#] signed in on firm [#firmId#]." );

		return { "user" : user, "token" : token.getPlainToken(), "expiresAt" : expiresAt };
	}

	/**
	 * Revoke the token the request was made with. Signing out ends that one
	 * sign-in only; other devices and integration tokens keep working.
	 */
	function signOut( required core.models.api.ApiToken token ){
		apiTokens.revoke( arguments.token.getId(), arguments.token.getFirmId() );
		return this;
	}

	private numeric function sessionMinutes(){
		return structKeyExists( settings, "signInTokenMinutes" ) ? val( settings.signInTokenMinutes ) : 720;
	}

}
