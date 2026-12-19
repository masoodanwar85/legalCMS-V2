/**
 * Written authorities to withdraw from a ledger (Uniform General Rules rr 42 and 46).
 *
 *     GET  /api/v1/trust-authorities?ledgerId=     trust.view      with what each has used and has left
 *     GET  /api/v1/trust-authorities/:id           trust.view
 *     POST /api/v1/trust-authorities               trust.withdraw  { ledgerId, basis, givenByName, givenOn, amountLimit,
 *                                                                     description, effectiveOn?, payeeName?, invoiceId?,
 *                                                                     billGivenOn? (required on a bill),
 *                                                                     documentId? }
 *     POST /api/v1/trust-authorities/:id/revoke    trust.withdraw  { reason, version }
 */
component extends="trust.models.TrustHandler" {

	property name="authorityService" inject="TrustAuthorityService@trust";

	variables.permissions = {
		"index"  : "trust.view",
		"show"   : "trust.view",
		"create" : "trust.withdraw",
		"revoke" : "trust.withdraw"
	};

	function index( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "ledgerId" ] ) ) {
			return;
		}

		return read( event, () => authorityService.forLedger( prc.currentFirm.getId(), currentUser( prc ), val( rc.ledgerId ) ) );
	}

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such authority." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "ledgerId", "basis", "givenByName", "givenOn", "amountLimit", "description" ] ) ) {
			return;
		}

		return created( event, prc, "trust_authority", () => authorityService.create( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

	function revoke( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "reason" ] ) ) {
			return;
		}

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "trust_authority",
			missingMessage  = "No such authority.",
			before          = before,
			work            = () => authorityService.revoke( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

	private struct function findInFirm( rc, prc ){
		return authorityService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );
	}

}
