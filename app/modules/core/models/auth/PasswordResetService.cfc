/**
 * Changing one's own password, and "forgot password" (A03.8).
 *
 * Forgetting: a request answers the same whether or not the address belongs
 * to anyone, so it cannot be used to find out who works at a firm. When it
 * does, a link with a random token goes to that address: single use, an hour
 * long, stored only as a hash, bound to the firm. Using it sets the password
 * and ends every sign-in the person has. Two-step stays on: a reset link
 * proves access to the mailbox, not to the phone.
 *
 * Changing: needs the current password, and ends the person's other sign-ins,
 * so a password changed because it leaked also shuts out whoever had it.
 */
component singleton {

	property name="resets"        inject="PasswordResetRepository@core";
	property name="users"         inject="UserRepository@core";
	property name="userService"   inject="UserService@core";
	property name="passwords"     inject="PasswordService@core";
	property name="tokens"        inject="ApiTokenRepository@core";
	property name="mail"          inject="MailService@core";
	property name="tenantContext" inject="TenantContext@core";
	property name="cache"         inject="cachebox:default";
	property name="log"           inject="logbox:logger:{this}";

	variables.LINK_MINUTES    = 60;
	// Per person: enough to retry, not enough to fill their inbox.
	variables.PER_USER_LIMIT  = 3;
	variables.PER_USER_WINDOW = 60;
	// Per address the requests come from, whatever email they name.
	variables.PER_CLIENT_LIMIT  = 10;
	variables.PER_CLIENT_WINDOW = 15;

	/**
	 * @linkBase  The firm's own address the request came in on, e.g.
	 *            https://demo.example.com. The handler works it out; the link
	 *            is that plus /reset-password?token=...
	 * @clientKey Who is asking (their IP address), for the rate limit.
	 *
	 * @throws Auth.TooManyRequests when this client has asked too often.
	 *         Said the same way whatever the email, so it reveals nothing.
	 */
	function requestReset( required string email, required string linkBase, required string clientKey ){
		throttleClient( arguments.clientKey );

		var firmId = tenantContext.getCurrentTenantId();
		var user   = users.findByEmailForFirm( lCase( trim( arguments.email ) ), firmId );

		if ( isNull( user ) || !user.isActive() ) {
			return this;
		}

		if ( resets.countSince( user.getId(), dateAdd( "n", -variables.PER_USER_WINDOW, now() ) ) >= variables.PER_USER_LIMIT ) {
			log.warn( "Password reset for user [#user.getId()#] on firm [#firmId#] not sent: limit reached." );
			return this;
		}

		var plain = "lcmr_" & randomHex( 32 );

		resets.create( user.getId(), hashValue( plain ), dateAdd( "n", variables.LINK_MINUTES, now() ) );

		var link = arguments.linkBase & "/reset-password?token=" & plain;

		try {
			mail.send(
				to      = user.getEmail(),
				subject = "Reset your LegalCMS password",
				body    = "Someone asked to reset the password for #user.getEmail()# at #tenantContext.getCurrentTenant().getName()#.#chr( 10 )##chr( 10 )#"
					& "To choose a new password, open this link within an hour:#chr( 10 )##chr( 10 )##link##chr( 10 )##chr( 10 )#"
					& "If it was not you, you can ignore this email. Your password has not changed."
			);
		} catch ( any e ) {
			// Logged where it happened. The answer stays the same, or a
			// failing mail server would tell an outsider the address is real.
			log.error( "Password reset email for user [#user.getId()#] not sent: #e.message#" );
		}

		return this;
	}

	/**
	 * @return The user whose password was set.
	 * @throws Auth.WeakPassword
	 * @throws Auth.InvalidResetLink when the link is unknown, used or expired.
	 */
	core.models.auth.User function resetWithLink( required string token, required string newPassword ){
		passwords.validate( arguments.newPassword );

		var found = len( trim( arguments.token ) ) ? resets.findLive( hashValue( trim( arguments.token ) ) ) : {};

		if ( !found.isEmpty() ) {
			var user = users.findById( found.user_id );
		}

		if ( found.isEmpty() || isNull( user ) || !user.isActive() || !user.belongsToFirm( tenantContext.getCurrentTenantId() ) || user.isSuperAdmin() ) {
			throw( type = "Auth.InvalidResetLink", message = "This link has expired or has already been used. Ask for a new one." );
		}

		transaction {
			if ( !resets.spend( found.id, user.getId() ) ) {
				throw( type = "Auth.InvalidResetLink", message = "This link has expired or has already been used. Ask for a new one." );
			}

			userService.changePassword( user.getId(), arguments.newPassword );
			tokens.revokeSignInsForUser( user.getId() );
		}

		return user;
	}

	/**
	 * @currentTokenId The sign-in making the request, which stays signed in.
	 * @throws Auth.InvalidPassword when the current password is wrong.
	 * @throws Auth.WeakPassword
	 */
	function changeOwnPassword(
		required core.models.auth.User user,
		required string currentPassword,
		required string newPassword,
		required numeric currentTokenId
	){
		if ( !passwords.verify( arguments.currentPassword, arguments.user.getPasswordHash() ) ) {
			throw( type = "Auth.InvalidPassword", message = "Your current password is not right.", extendedInfo = "currentPassword" );
		}

		try {
			passwords.validate( arguments.newPassword );
		} catch ( any e ) {
			// The same refusal, named for this form's field.
			throw( type = e.type, message = e.message, extendedInfo = "newPassword" );
		}

		transaction {
			userService.changePassword( arguments.user.getId(), arguments.newPassword );
			tokens.revokeSignInsForUser( arguments.user.getId(), arguments.currentTokenId );
		}

		return this;
	}

	/* ---------------------------------------------------------------------- */

	private function throttleClient( required string clientKey ){
		var key   = "pwreset:" & tenantContext.getCurrentTenantId() & ":" & arguments.clientKey;
		var count = val( cache.get( key ) ?: 0 );

		if ( count >= variables.PER_CLIENT_LIMIT ) {
			throw( type = "Auth.TooManyRequests", message = "Too many requests. Wait a few minutes and try again." );
		}

		// shortcut: a per-server cache, so each server in a cluster counts on its own; move to a shared cache when there is more than one.
		cache.set( key, count + 1, variables.PER_CLIENT_WINDOW, 0 );
	}

	private string function hashValue( required string plain ){
		return lCase( hash( arguments.plain, "SHA-256", "utf-8" ) );
	}

	private string function randomHex( required numeric size ){
		var bytes = createObject( "java", "java.lang.reflect.Array" ).newInstance( createObject( "java", "java.lang.Byte" ).TYPE, javacast( "int", arguments.size ) );

		createObject( "java", "java.security.SecureRandom" ).init().nextBytes( bytes );

		return lCase( binaryEncode( bytes, "hex" ) );
	}

}
