/**
 * Estimates of a matter's legal costs, numbered, never edited.
 *
 *     GET  /api/v1/cost-estimates?matterId=   billing.view
 *     POST /api/v1/cost-estimates             billing.manage  { matterId, amountExGst, basis, providedOn? }
 */
component extends="billing.models.BillingHandler" {

	property name="costsService" inject="CostsService@billing";

	variables.permissions = {
		"index"  : "billing.view",
		"create" : "billing.manage"
	};

	function index( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId" ] ) ) {
			return;
		}

		return read( event, () => costsService.listEstimates( prc.currentFirm.getId(), currentUser( prc ), val( rc.matterId ) ) );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId", "amountExGst", "basis" ] ) ) {
			return;
		}

		return created( event, prc, "cost_estimate", () => costsService.createEstimate( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

}
