/**
 * Plans to pay the beneficiaries of an estate. Read them with GET /api/v1/estates/:id.
 *
 *     POST  /api/v1/estate-distribution-plans               estates.manage   { estateId, title, lines: [ { entitlementId, amount } ],
 *                                                                              reserveAmount?, reserveReason? }
 *     PATCH /api/v1/estate-distribution-plans/:id           estates.manage   a draft; lines that are sent replace them all
 *     POST  /api/v1/estate-distribution-plans/:id/approve   estates.approve  { note?, version }   supersedes the plan approved before
 *     POST  /api/v1/estate-distribution-plans/:id/discard   estates.manage   { version }
 */
component extends="billing.models.BillingHandler" {

	property name="distributionService" inject="DistributionService@estates";

	variables.permissions = {
		"create"  : "estates.manage",
		"update"  : "estates.manage",
		"approve" : "estates.approve",
		"discard" : "estates.manage"
	};

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "estateId", "title", "lines" ] ) ) {
			return;
		}

		return created( event, prc, "estate_distribution_plan", () => distributionService.createPlan( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

	function update( event, rc, prc ){
		var before = distributionService.getPlan( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "estate_distribution_plan",
			missingMessage  = "No such distribution plan.",
			before          = before,
			work            = () => distributionService.updatePlan( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

	function approve( event, rc, prc ){
		var before = distributionService.getPlan( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "estate_distribution_plan",
			missingMessage  = "No such distribution plan.",
			before          = before,
			work            = function(){
				var outcome = distributionService.approve( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc );

				if ( !outcome.superseded.isEmpty() ) {
					recordChange( prc, "update", "estate_distribution_plan", outcome.superseded.after.id, outcome.superseded.before, outcome.superseded.after );
				}

				return outcome.plan;
			},
			versionRequired = true
		);
	}

	function discard( event, rc, prc ){
		var before = distributionService.getPlan( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "estate_distribution_plan",
			missingMessage  = "No such distribution plan.",
			before          = before,
			work            = () => distributionService.discard( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version ),
			versionRequired = true
		);
	}

}
