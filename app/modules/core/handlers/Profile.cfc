/**
 * The signed-in person's own account.
 *
 *     GET  /api/v1/profile                     { user, twoStep: { enabled, required, available, recoveryCodesLeft } }
 *     POST /api/v1/profile/two-step/setup      -> { secret, uri }
 *     POST /api/v1/profile/two-step/confirm    { code } -> { recoveryCodes }
 *     POST /api/v1/profile/two-step/disable    { password }
 *
 * Every action works on the user the token belongs to and takes no user id,
 * so nobody can reach another person's account through it.
 */
component extends="core.models.api.ApiHandler" {

	property name="twoStepService" inject="TwoStepService@core";

	variables.permissions = { "$every" : "$authenticated" };

	function show( event, rc, prc ){
		return respond(
			event = event,
			data  = {
				"user"    : prc.currentUser.getMemento(),
				"twoStep" : twoStepService.statusFor( prc.currentUser )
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
