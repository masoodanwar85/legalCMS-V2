/**
 * A person's own notification settings, for their profile. Always the
 * signed-in person's, in the firm this request is for: the handler passes
 * the user, never an id from the request.
 */
component singleton {

	property name="preferences"   inject="NotificationPreferenceRepository@core";
	property name="mail"          inject="MailService@core";
	property name="tenantContext" inject="TenantContext@core";

	/**
	 * @return { emailReminders, emailAvailable } where emailAvailable says
	 *         whether this server can send mail at all, so the screen can say
	 *         so rather than offer a switch that does nothing
	 */
	struct function forUser( required core.models.auth.User user ){
		return {
			"emailReminders" : variables.preferences.emailRemindersOn( variables.tenantContext.getCurrentTenantId(), arguments.user.getId() ),
			"emailAvailable" : variables.mail.isConfigured()
		};
	}

	/**
	 * @given  true or false
	 * @throws Notifications.InvalidSetting
	 */
	struct function setEmailReminders( required core.models.auth.User user, required any given ){
		var enabled = readBoolean( arguments.given );

		variables.preferences.setEmailReminders( variables.tenantContext.getCurrentTenantId(), arguments.user.getId(), enabled );

		return forUser( arguments.user );
	}

	/**
	 * Numbers refused: `isBoolean()` alone would read 0.5 as true. A JSON
	 * boolean can reach here as "YES"/"NO" on ACF, so those pass.
	 */
	private boolean function readBoolean( required any given ){
		if ( isSimpleValue( arguments.given ) && isBoolean( arguments.given ) && !isNumeric( arguments.given ) ) {
			return arguments.given ? true : false;
		}

		throw( type = "Notifications.InvalidSetting", message = "Must be true or false.", extendedInfo = "emailReminders" );
	}

}
