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
	property name="twoStep"         inject="TwoStepService@core";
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
	 * Verify the credentials and, unless a second step is needed, issue a
	 * sign-in token for the current firm.
	 *
	 * @return `{ user, token, expiresAt }` when signed in. `token` is the plain
	 *         value, returned exactly once; only its hash is stored.
	 *         `{ user, twoStep, challenge, expiresAt }` when a code is needed
	 *         first (`two_step`) or the firm requires two-step and the user
	 *         has not set it up (`setup`). No token exists yet in either case.
	 */
	struct function signIn( required string email, required string password ){
		var user   = verifyCredentials( arguments.email, arguments.password );
		var firmId = tenantContext.getCurrentTenantId();

		if ( twoStep.isEnabled( user.getId() ) ) {
			return secondStep( user, "two_step" );
		}

		if ( twoStep.isRequired( firmId ) ) {
			return secondStep( user, "setup" );
		}

		return issueSession( user );
	}

	/**
	 * The second step: a code from the app, or a recovery code.
	 *
	 * @throws Auth.InvalidChallenge   when the challenge is unknown, spent or expired.
	 * @throws Auth.InvalidCredentials when the code is wrong.
	 */
	struct function completeTwoStep( required string challenge, string code = "", string recoveryCode = "" ){
		var opened = twoStep.openChallenge( arguments.challenge, "two_step" );
		var user   = activeUser( opened.userId );
		var passed = len( trim( arguments.recoveryCode ) )
			? twoStep.checkRecoveryCode( user.getId(), arguments.recoveryCode )
			: twoStep.checkCode( user.getId(), arguments.code );

		if ( !passed ) {
			twoStep.failChallenge( opened.id );
			log.warn( "Wrong two-step code for user [#user.getId()#] on firm [#tenantContext.getCurrentTenantId()#]." );
			throw( type = "Auth.InvalidCredentials", message = "That code is not right." );
		}

		twoStep.spendChallenge( opened.id );

		return issueSession( user );
	}

	/**
	 * Setting two-step up while signing in, when the firm requires it.
	 *
	 * @return { secret, uri }
	 */
	struct function beginRequiredSetup( required string challenge ){
		var opened = twoStep.openChallenge( arguments.challenge, "setup" );

		return twoStep.beginSetup( activeUser( opened.userId ) );
	}

	/**
	 * @return `{ user, token, expiresAt, recoveryCodes }`
	 * @throws Auth.InvalidCode when the code is wrong; the attempt is counted.
	 */
	struct function confirmRequiredSetup( required string challenge, required string code ){
		var opened = twoStep.openChallenge( arguments.challenge, "setup" );
		var user   = activeUser( opened.userId );
		var codes  = [];

		try {
			codes = twoStep.confirmSetup( user, arguments.code );
		} catch ( any e ) {
			if ( e.type == "Auth.InvalidCode" ) {
				twoStep.failChallenge( opened.id );
			}
			rethrow;
		}

		twoStep.spendChallenge( opened.id );

		var result = issueSession( user );

		result[ "recoveryCodes" ] = codes;

		return result;
	}

	/** @return `{ user, token, expiresAt }` */
	private struct function issueSession( required core.models.auth.User user ){
		var firmId    = tenantContext.getCurrentTenantId();
		var expiresAt = dateAdd( "n", sessionMinutes(), now() );

		var token = apiTokens.issue(
			firmId    = firmId,
			userId    = arguments.user.getId(),
			name      = "Web sign-in",
			expiresAt = expiresAt,
			signIn    = true
		);

		log.info( "User [#arguments.user.getId()#] signed in on firm [#firmId#]." );

		return { "user" : arguments.user, "token" : token.getPlainToken(), "expiresAt" : expiresAt };
	}

	private struct function secondStep( required core.models.auth.User user, required string purpose ){
		var issued = twoStep.issueChallenge( arguments.user.getId(), arguments.purpose );

		return {
			"user"      : arguments.user,
			"twoStep"   : arguments.purpose,
			"challenge" : issued.challenge,
			"expiresAt" : issued.expiresAt
		};
	}

	/** The challenge's user, if they can still sign in here. */
	private core.models.auth.User function activeUser( required numeric userId ){
		var user = userRepository.findById( arguments.userId );

		if ( isNull( user ) || !user.isActive() || !user.belongsToFirm( tenantContext.getCurrentTenantId() ) ) {
			throw( type = "Auth.InvalidChallenge", message = "That sign-in has expired. Sign in again." );
		}

		return user;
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
