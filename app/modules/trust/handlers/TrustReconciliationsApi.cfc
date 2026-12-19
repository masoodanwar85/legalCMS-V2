/**
 * Monthly trust account reconciliations (Uniform General Rules r 48).
 *
 *     GET  /api/v1/trust-reconciliations[?trustAccountId=]   trust.view       newest first
 *     GET  /api/v1/trust-reconciliations/:id                 trust.view
 *     POST /api/v1/trust-reconciliations                     trust.reconcile  { trustAccountId, periodEnd, statementBalance,
 *                                                                               outstandingDeposits?, unpresentedPayments?,
 *                                                                               otherAdjustments?, adjustmentsNote? }
 *     POST /api/v1/trust-reconciliations/:id/review          trust.reconcile  { note?, version }  not by the preparer
 *
 * Where the account stood before the bank's figures are entered is
 * /api/v1/trust-positions.
 */
component extends="trust.models.TrustHandler" {

	property name="reconciliationService" inject="TrustReconciliationService@trust";

	variables.permissions = {
		"index"  : "trust.view",
		"show"   : "trust.view",
		"create" : "trust.reconcile",
		"review" : "trust.reconcile"
	};

	function index( event, rc, prc ){
		return read( event, () => reconciliationService.list( prc.currentFirm.getId(), rc ) );
	}

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such reconciliation." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "trustAccountId", "periodEnd", "statementBalance" ] ) ) {
			return;
		}

		return created( event, prc, "trust_reconciliation", () => reconciliationService.create( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

	function review( event, rc, prc ){
		var before = findInFirm( rc, prc );

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "trust_reconciliation",
			missingMessage  = "No such reconciliation.",
			before          = before,
			work            = () => reconciliationService.review( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

	private struct function findInFirm( rc, prc ){
		return reconciliationService.get( prc.currentFirm.getId(), routeId( rc ) );
	}

}
