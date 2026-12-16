/**
 * How a matter is charged, each rule from a date.
 *
 *     GET  /api/v1/charging-rules?matterId=   billing.view
 *     POST /api/v1/charging-rules             billing.manage  { matterId, effectiveFrom, basis (hourly, fixed_fee),
 *                                                               billingUnitMinutes?, hourlyRate?, fixedFeeAmount?, note? }
 *
 * Never edited: a change is a new rule from a later date.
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

		return read( event, () => costsService.listRules( prc.currentFirm.getId(), currentUser( prc ), val( rc.matterId ) ) );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId", "effectiveFrom", "basis" ] ) ) {
			return;
		}

		return created( event, prc, "charging_rule", () => costsService.createRule( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

}
