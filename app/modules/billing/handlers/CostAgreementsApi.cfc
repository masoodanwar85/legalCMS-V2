/**
 * Costs agreements: each version drafted, then signed once.
 *
 *     GET   /api/v1/cost-agreements?matterId=    billing.view
 *     GET   /api/v1/cost-agreements/:id          billing.view
 *     POST  /api/v1/cost-agreements              billing.manage  { matterId, title, termsSummary?, documentId? }
 *     PATCH /api/v1/cost-agreements/:id          billing.manage  title, termsSummary, documentId (any), version?  a draft only
 *     POST  /api/v1/cost-agreements/:id/sign     billing.manage  { signedOn, signedByName, evidenceNote?, version }
 *
 * Signing supersedes the matter's earlier signed agreement.
 */
component extends="billing.models.BillingHandler" {

	property name="costsService" inject="CostsService@billing";

	variables.permissions = {
		"index"  : "billing.view",
		"show"   : "billing.view",
		"create" : "billing.manage",
		"update" : "billing.manage",
		"sign"   : "billing.manage"
	};

	function index( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId" ] ) ) {
			return;
		}

		return read( event, () => costsService.listAgreements( prc.currentFirm.getId(), currentUser( prc ), val( rc.matterId ) ) );
	}

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such costs agreement." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId", "title" ] ) ) {
			return;
		}

		return created( event, prc, "cost_agreement", () => costsService.createAgreement( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		return change( event, rc, prc, "cost_agreement", "No such costs agreement.", before, () => costsService.updateAgreement(
			prc.currentFirm.getId(),
			currentUser( prc ),
			before.id,
			before.version,
			rc
		) );
	}

	function sign( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "signedOn", "signedByName" ] ) ) {
			return;
		}

		// Whoever records the signature must have seen this version of it.
		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "cost_agreement",
			missingMessage  = "No such costs agreement.",
			before          = before,
			work            = () => costsService.signAgreement( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

	private struct function findInFirm( rc, prc ){
		return costsService.getAgreement( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );
	}

}
