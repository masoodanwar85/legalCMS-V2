/**
 * Grants made on an estate, whether or not the firm applied for them.
 *
 *     POST  /api/v1/probate-grants       estates.manage  { estateId, applicationId?, grantKind, grantedOn, grantedTo, courtName,
 *                                                          grantReference?, note? }   with an application, marks it granted
 *     PATCH /api/v1/probate-grants/:id   estates.manage
 */
component extends="billing.models.BillingHandler" {

	property name="probateService" inject="ProbateService@estates";

	variables.permissions = {
		"create" : "estates.manage",
		"update" : "estates.manage"
	};

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "estateId", "grantKind", "grantedOn", "grantedTo", "courtName" ] ) ) {
			return;
		}

		return created( event, prc, "probate_grant", function(){
			var outcome = probateService.createGrant( prc.currentFirm.getId(), currentUser( prc ), rc );

			if ( !outcome.application.isEmpty() ) {
				recordChange( prc, "update", "probate_application", outcome.application.after.id, outcome.application.before, outcome.application.after );
			}

			return outcome.grant;
		} );
	}

	function update( event, rc, prc ){
		var before = probateService.getGrant( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "probate_grant",
			missingMessage  = "No such grant.",
			before          = before,
			work            = () => probateService.updateGrant( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

}
