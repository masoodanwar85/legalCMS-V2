/**
 * Trust account statements given to a person (Uniform General Rules r 52).
 * The statement records what was given: the period, the balances and who it
 * went to. The ledger page prints the entries.
 *
 *     GET  /api/v1/trust-statements?ledgerId=   trust.view
 *     POST /api/v1/trust-statements             trust.reconcile  { ledgerId, periodFrom, periodTo, reason, issuedOn?, sentToName? }
 */
component extends="trust.models.TrustHandler" {

	property name="accountService" inject="TrustAccountService@trust";

	variables.permissions = {
		"index"  : "trust.view",
		"create" : "trust.reconcile"
	};

	function index( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "ledgerId" ] ) ) {
			return;
		}

		return read( event, () => accountService.listStatements( prc.currentFirm.getId(), currentUser( prc ), val( rc.ledgerId ) ) );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "ledgerId", "periodFrom", "periodTo", "reason" ] ) ) {
			return;
		}

		return created( event, prc, "trust_statement", () => accountService.recordStatement( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

}
