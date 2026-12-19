/**
 * Where a trust account stood at a date, worked out and not saved: the cash
 * book balance, the ledger trial balance and how many ledgers are in debit.
 * The reconciliation screen shows it before the bank's figures go in.
 *
 *     GET /api/v1/trust-positions?trustAccountId=&periodEnd=   trust.reconcile
 */
component extends="trust.models.TrustHandler" {

	property name="reconciliationService" inject="TrustReconciliationService@trust";

	variables.permissions = {
		"index" : "trust.reconcile"
	};

	function index( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "trustAccountId", "periodEnd" ] ) ) {
			return;
		}

		return read( event, () => reconciliationService.preview( prc.currentFirm.getId(), rc ) );
	}

}
