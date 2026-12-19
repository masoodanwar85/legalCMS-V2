/**
 * Money received into trust (Uniform General Rules rr 36 and 37).
 *
 *     POST /api/v1/trust-receipts   trust.receipt  { ledgerId, amount, receivedOn, paymentForm, payerName, purpose,
 *                                                    reference?, drawerName?, drawerBank?, drawerBranch?, depositedOn? }
 *                                                    header Idempotency-Key: a repeat answers 200 with the first
 *
 * Receipts are listed and read through /api/v1/trust-transactions.
 */
component extends="trust.models.TrustHandler" {

	property name="postingService" inject="TrustPostingService@trust";

	variables.permissions = {
		"create" : "trust.receipt"
	};

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "ledgerId", "amount", "receivedOn", "paymentForm", "payerName", "purpose" ] ) ) {
			return;
		}

		return posted( event, () => postingService.receipt( prc.currentFirm.getId(), currentUser( prc ), rc, idempotencyKey( event ), auditor( prc ) ) );
	}

}
