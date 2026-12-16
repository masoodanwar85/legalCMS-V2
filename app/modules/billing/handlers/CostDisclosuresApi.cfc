/**
 * Records that a matter's costs were disclosed: when, how, to whom, and the
 * document that shows it. Whether and when disclosure is required is the
 * firm's judgement under the Legal Profession Uniform Law; it is not decided here.
 *
 *     GET  /api/v1/cost-disclosures?matterId=   billing.view
 *     POST /api/v1/cost-disclosures             billing.manage  { matterId, disclosedOn, disclosureMethod, recipientName,
 *                                                                 costEstimateId?, documentId?, summary? }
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

		return read( event, () => costsService.listDisclosures( prc.currentFirm.getId(), currentUser( prc ), val( rc.matterId ) ) );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId", "disclosedOn", "disclosureMethod", "recipientName" ] ) ) {
			return;
		}

		return created( event, prc, "cost_disclosure", () => costsService.createDisclosure( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

}
