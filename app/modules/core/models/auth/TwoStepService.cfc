/**
 * Two-step sign-in (A03.6): a code from an authenticator app after the
 * password, or one of ten single-use recovery codes.
 *
 * Turning it on is two calls: `beginSetup` makes a secret and keeps it
 * pending, `confirmSetup` turns it on only once the person has typed a code
 * from it, so nobody is locked out by a QR code their app never read.
 *
 * Between the password and the code there is a challenge, not a token: a
 * random value, stored hashed, good for a few minutes, spent on success and
 * after five wrong codes. It opens nothing but the next step of signing in.
 *
 * Integration tokens are not touched by any of this: they are issued by an
 * admin, not by signing in, and two-step is about the person at a keyboard.
 */
component singleton {

	property name="repository"    inject="TwoStepRepository@core";
	property name="totp"          inject="TotpService@core";
	property name="secretBox"     inject="SecretBox@core";
	property name="passwords"     inject="PasswordService@core";
	property name="firms"         inject="FirmService@core";
	property name="tenantContext" inject="TenantContext@core";
	property name="users"         inject="UserService@core";

	variables.REQUIRE_KEY       = "security.require_two_step";
	variables.CHALLENGE_MINUTES = { "two_step" : 5, "setup" : 15 };
	variables.MAX_ATTEMPTS      = 5;
	variables.LOCK_ATTEMPTS     = 10;
	variables.LOCK_MINUTES      = 30;
	variables.RECOVERY_COUNT    = 10;

	/* ------------------------------------------------------------ status */

	boolean function isEnabled( required numeric userId ){
		var found = repository.findSecret( arguments.userId );

		return !found.isEmpty() && isDate( found.enabledAt );
	}

	boolean function isRequired( required numeric firmId ){
		return firms.getSetting( arguments.firmId, variables.REQUIRE_KEY ) == "true";
	}

	function setRequired( required numeric firmId, required boolean isOn ){
		firms.setSetting( arguments.firmId, variables.REQUIRE_KEY, arguments.isOn ? "true" : "false" );

		return this;
	}

	/** What a person sees on their profile. */
	struct function statusFor( required core.models.auth.User user ){
		var enabled = isEnabled( arguments.user.getId() );

		return {
			"enabled"           : enabled,
			"required"          : isRequired( tenantContext.getCurrentTenantId() ),
			"available"         : secretBox.isConfigured(),
			"recoveryCodesLeft" : enabled ? javacast( "int", repository.countUnusedRecoveryCodes( arguments.user.getId() ) ) : 0
		};
	}

	/* ------------------------------------------------------------- setup */

	/**
	 * @return { secret, uri }: the secret as text, and the otpauth:// address
	 *         the browser draws as a QR code. Neither leaves this server any
	 *         other way.
	 *
	 * @throws Auth.TwoStepUnavailable when the encryption key is missing.
	 * @throws Auth.TwoStepExists      when it is already on.
	 */
	struct function beginSetup( required core.models.auth.User user ){
		secretBox.requireKey();

		if ( isEnabled( arguments.user.getId() ) ) {
			throw( type = "Auth.TwoStepExists", message = "Two-step sign-in is already on." );
		}

		var secret = totp.newSecret();

		repository.savePendingSecret( arguments.user.getId(), secretBox.seal( secret ) );

		var issuer = tenantContext.hasCurrentTenant() ? tenantContext.getCurrentTenant().getName() : "LegalCMS";

		return { "secret" : secret, "uri" : totp.uriFor( secret, "LegalCMS " & issuer, arguments.user.getEmail() ) };
	}

	/**
	 * @return The ten recovery codes, in the clear, this once.
	 *
	 * @throws Auth.InvalidCode when there is no pending secret or the code is wrong.
	 */
	array function confirmSetup( required core.models.auth.User user, required string code ){
		var found = repository.findSecret( arguments.user.getId() );

		if ( found.isEmpty() || isDate( found.enabledAt ) ) {
			throw( type = "Auth.InvalidCode", message = "Start setting up two-step sign-in first.", extendedInfo = "code" );
		}

		var step = totp.verify( secretBox.open( found.secretEncrypted ), arguments.code );

		if ( step == 0 || !repository.enable( arguments.user.getId(), step ) ) {
			throw( type = "Auth.InvalidCode", message = "That code is not right. Check the time on your phone and try the newest code.", extendedInfo = "code" );
		}

		return newRecoveryCodes( arguments.user.getId() );
	}

	/**
	 * Turn it off from one's own profile. Needs the password, and is refused
	 * while the firm requires two-step.
	 *
	 * @throws Auth.InvalidPassword
	 * @throws Auth.InvalidTwoStep when the firm requires it.
	 */
	function disable( required core.models.auth.User user, required string password ){
		if ( !passwords.verify( arguments.password, arguments.user.getPasswordHash() ) ) {
			throw( type = "Auth.InvalidPassword", message = "That password is not right.", extendedInfo = "password" );
		}

		if ( isRequired( tenantContext.getCurrentTenantId() ) ) {
			throw( type = "Auth.InvalidTwoStep", message = "Your firm requires two-step sign-in, so it cannot be turned off." );
		}

		repository.removeAll( arguments.user.getId() );

		return this;
	}

	/**
	 * An administrator's reset, for someone who lost their phone and their codes.
	 * An owner's two-step can be reset only by another owner (or a super admin),
	 * so `users.update` alone cannot strip an owner's second factor.
	 *
	 * @throws Auth.OwnerOnlyForbidden
	 */
	function reset( required core.models.auth.User user, required core.models.auth.User actor ){
		if ( !arguments.actor.isSuperAdmin() && users.isOwner( arguments.user ) && !users.isOwner( arguments.actor ) ) {
			throw( type = "Auth.OwnerOnlyForbidden", message = "Only an owner can reset an owner's two-step sign-in." );
		}

		repository.removeAll( arguments.user.getId() );

		return this;
	}

	/* ------------------------------------------------------------ checks */

	/** A code from the app, accepted at most once. */
	boolean function checkCode( required numeric userId, required string code ){
		var found = repository.findSecret( arguments.userId );

		if ( found.isEmpty() || !isDate( found.enabledAt ) ) {
			return false;
		}

		var step = totp.verify( secretBox.open( found.secretEncrypted ), arguments.code );

		return step > 0 && repository.claimStep( arguments.userId, step );
	}

	boolean function checkRecoveryCode( required numeric userId, required string code ){
		var normal = normaliseRecoveryCode( arguments.code );

		return len( normal ) == 16 && repository.useRecoveryCode( arguments.userId, hashValue( normal ) );
	}

	/* -------------------------------------------------------- challenges */

	/** @return { challenge, expiresAt } with the plain challenge, this once. */
	/**
	 * @throws Auth.TooManyRequests after LOCK_ATTEMPTS wrong codes in
	 *         LOCK_MINUTES: each challenge allows five, so without this someone
	 *         with the password could sign in again and again and keep guessing.
	 */
	struct function issueChallenge( required numeric userId, required string purpose ){
		if ( repository.failedAttemptsSince( arguments.userId, dateAdd( "n", -variables.LOCK_MINUTES, now() ) ) >= variables.LOCK_ATTEMPTS ) {
			throw( type = "Auth.TooManyRequests", message = "Too many wrong codes. Try again in #variables.LOCK_MINUTES# minutes." );
		}

		var plain     = "lcmc_" & randomHex( 32 );
		var expiresAt = dateAdd( "n", variables.CHALLENGE_MINUTES[ arguments.purpose ], now() );

		repository.createChallenge( arguments.userId, arguments.purpose, hashValue( plain ), expiresAt );

		return { "challenge" : plain, "expiresAt" : expiresAt };
	}

	/**
	 * A live challenge for this purpose on the current firm.
	 *
	 * @return { id, userId }
	 * @throws Auth.InvalidChallenge for every reason, with one message.
	 */
	struct function openChallenge( required string plain, required string purpose ){
		var row = len( trim( arguments.plain ) ) ? repository.findLiveChallenge( hashValue( trim( arguments.plain ) ) ) : {};

		if ( row.isEmpty() || row.purpose != arguments.purpose ) {
			throw( type = "Auth.InvalidChallenge", message = "That sign-in has expired. Sign in again." );
		}

		return { "id" : row.id, "userId" : row.user_id };
	}

	function failChallenge( required numeric challengeId ){
		repository.recordFailedAttempt( arguments.challengeId, variables.MAX_ATTEMPTS );

		return this;
	}

	/** @throws Auth.InvalidChallenge when another request spent it first. */
	function spendChallenge( required numeric challengeId ){
		if ( !repository.consumeChallenge( arguments.challengeId ) ) {
			throw( type = "Auth.InvalidChallenge", message = "That sign-in has expired. Sign in again." );
		}

		return this;
	}

	/* ---------------------------------------------------------- helpers */

	private array function newRecoveryCodes( required numeric userId ){
		var codes  = [];
		var hashes = [];

		for ( var i = 1; i <= variables.RECOVERY_COUNT; i++ ) {
			// 10 random bytes as Base32: 16 characters, 80 bits.
			var normal = totp.base32Encode( randomBytes( 10 ) );

			codes.append( mid( normal, 1, 4 ) & "-" & mid( normal, 5, 4 ) & "-" & mid( normal, 9, 4 ) & "-" & mid( normal, 13, 4 ) );
			hashes.append( hashValue( normal ) );
		}

		repository.replaceRecoveryCodes( arguments.userId, hashes );

		return codes;
	}

	private string function normaliseRecoveryCode( required string code ){
		return uCase( reReplace( arguments.code, "[^A-Za-z2-7]", "", "all" ) );
	}

	/**
	 * SHA-256, not BCrypt: a recovery code carries 80 random bits and a
	 * challenge 256, so there is no dictionary to slow down, and every guess
	 * also costs a password and a spent attempt.
	 */
	private string function hashValue( required string plain ){
		return lCase( hash( arguments.plain, "SHA-256", "utf-8" ) );
	}

	private function randomBytes( required numeric size ){
		var bytes = createObject( "java", "java.lang.reflect.Array" ).newInstance( createObject( "java", "java.lang.Byte" ).TYPE, javacast( "int", arguments.size ) );

		createObject( "java", "java.security.SecureRandom" ).init().nextBytes( bytes );

		return bytes;
	}

	private string function randomHex( required numeric size ){
		return lCase( binaryEncode( randomBytes( arguments.size ), "hex" ) );
	}

}
