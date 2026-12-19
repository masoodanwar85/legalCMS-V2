/**
 * Month ends still to be reconciled, each with the day it is due (Uniform General Rules r 48(3)).
 *
 *     GET /api/v1/trust-deadlines   trust.view
 *         { today, holidaysRecorded, reconciliations: [ { trustAccountId, accountName, periodEnd, dueOn, overdue } ] }
 */
component extends="trust.models.TrustHandler" {

	property name="reconciliationService" inject="TrustReconciliationService@trust";

	variables.permissions = {
		"index" : "trust.view"
	};

	function index( event, rc, prc ){
		return read( event, () => reconciliationService.outstanding( prc.currentFirm.getId() ) );
	}

}
