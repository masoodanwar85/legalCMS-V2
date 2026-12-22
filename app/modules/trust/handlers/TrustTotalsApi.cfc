/**
 * What the firm holds in trust, for the dashboard.
 *
 *     GET /api/v1/trust-totals   trust.view
 *         { held, inDebit, accounts: [ { trustAccountId, accountName, held, ledgers, inDebit } ] }
 *
 * Adds up only the ledgers of matters the user may see, so for someone behind
 * a wall it is less than the bank balance. `ledgers` counts those not at nothing.
 */
component extends="trust.models.TrustHandler" {

	property name="accountService" inject="TrustAccountService@trust";

	variables.permissions = { "index" : "trust.view" };

	function index( event, rc, prc ){
		return read( event, () => accountService.totals( prc.currentFirm.getId(), currentUser( prc ) ) );
	}

}
