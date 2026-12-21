/**
 * The signed-in person's own account.
 *
 *     GET  /api/v1/profile                     { user, twoStep: { enabled, required, available, recoveryCodesLeft },
 *                                                notifications: { emailReminders, emailAvailable } }
 *     POST /api/v1/profile/two-step/setup      -> { secret, uri }
 *     POST /api/v1/profile/two-step/confirm    { code } -> { recoveryCodes }
 *     POST /api/v1/profile/two-step/disable    { password }
 *     POST /api/v1/profile/password            { currentPassword, newPassword } -> ends the person's other sign-ins
 *     PUT  /api/v1/profile/notifications       { emailReminders } -> { emailReminders, emailAvailable }
 *
 * Every action works on the user the token belongs to and takes no user id,
 * so nobody can reach another person's account through it.
 */
component extends="core.models.api.ApiHandler" {

	property name="twoStepService" inject="TwoStepService@core";
	property name="resets"         inject="PasswordResetService@core";
	property name="notifications"  inject="NotificationSettingsService@core";

	variables.permissions = { "$every" : "$authenticated" };

	function show( event, rc, prc ){
		return respond(
			event = event,
			data  = {
				"user"    : prc.currentUser.getMemento(),
				"twoStep"       : twoStepService.statusFor( prc.currentUser ),
				"notifications" : notifications.forUser( prc.currentUser )
			}
		);
	}

	function twoStepSetup( event, rc, prc ){
		try {
			var result = twoStepService.beginSetup( prc.currentUser );
		} catch ( any e ) {
			return failProfile( event, e );
		}

		return respond( event = event, data = result );
	}

	function twoStepConfirm( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "code" ] ) ) {
			return;
		}

		try {
			var codes = twoStepService.confirmSetup( prc.currentUser, textOf( rc, "code" ) );
		} catch ( any e ) {
			return failProfile( event, e );
		}

		recordChange( prc, "update", "user_two_step", prc.currentUser.getId(), { "enabled" : false }, { "enabled" : true } );

		return respond( event = event, data = { "recoveryCodes" : codes } );
	}

	function twoStepDisable( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "password" ] ) ) {
			return;
		}

		try {
			twoStepService.disable( prc.currentUser, textOf( rc, "password" ) );
		} catch ( any e ) {
			return failProfile( event, e );
		}

		recordChange( prc, "update", "user_two_step", prc.currentUser.getId(), { "enabled" : true }, { "enabled" : false } );

		return respond( event = event, data = twoStepService.statusFor( prc.currentUser ) );
	}

	function changePassword( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "currentPassword", "newPassword" ] ) ) {
			return;
		}

		try {
			resets.changeOwnPassword(
				user            = prc.currentUser,
				currentPassword = textOf( rc, "currentPassword" ),
				newPassword     = textOf( rc, "newPassword" ),
				currentTokenId  = prc.currentToken.getId()
			);
		} catch ( any e ) {
			return failProfile( event, e );
		}

		recordChange( prc, "update", "user", prc.currentUser.getId(), {}, { "password" : "changed by its owner" } );

		return respond( event = event, data = { "message" : "Your password has been changed. Your other sign-ins have been ended." } );
	}

	function updateNotifications( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "emailReminders" ] ) ) {
			return;
		}

		var before = notifications.forUser( prc.currentUser );

		try {
			var after = notifications.setEmailReminders( prc.currentUser, rc.emailReminders );
		} catch ( any e ) {
			return failProfile( event, e );
		}

		recordChange(
			prc,
			"update",
			"notification_preference",
			prc.currentUser.getId(),
			{ "emailReminders" : before.emailReminders },
			{ "emailReminders" : after.emailReminders }
		);

		return respond( event = event, data = after );
	}

	/* ---------------------------------------------------------------------- */

	private function failProfile( event, required any exception ){
		if ( arguments.exception.type == "Auth.TwoStepUnavailable" ) {
			return fail( event, 503, "two_step_unavailable", arguments.exception.message );
		}

		return failFromException( event, arguments.exception );
	}

	/** Not trimmed: a password may end in a space. */
	private string function textOf( required struct rc, required string name ){
		return structKeyExists( arguments.rc, arguments.name ) && isSimpleValue( arguments.rc[ arguments.name ] ) ? arguments.rc[ arguments.name ] : "";
	}

}
