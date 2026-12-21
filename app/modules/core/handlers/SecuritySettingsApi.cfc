/**
 * The firm's sign-in rules.
 *
 *     GET /api/v1/security-settings   firm.view
 *     PUT /api/v1/security-settings   firm.settings.manage   { requireTwoStep?, idleMinutes? }
 *
 * firm.settings.manage is the owner's by default. Turning on requireTwoStep
 * does not end anyone's session: each person is asked to set two-step up the
 * next time they sign in.
 */
component extends="core.models.api.ApiHandler" {

	property name="security" inject="SecuritySettingsService@core";

	variables.permissions = {
		"show"   : "firm.view",
		"update" : "firm.settings.manage"
	};

	function show( event, rc, prc ){
		return respond( event = event, data = security.getSettings( prc.currentFirm.getId() ) );
	}

	function update( event, rc, prc ){
		var firmId = prc.currentFirm.getId();
		var before = security.getSettings( firmId );
		var after  = {};

		try {
			after = security.saveSettings( firmId, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "security_settings", firmId, before, after );

		return respond( event = event, data = after );
	}

}
