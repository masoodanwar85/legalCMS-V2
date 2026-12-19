/**
 * Money paid out of trust by cheque or EFT (Uniform Law s 144, Uniform General Rules rr 42 and 43).
 *
 *     POST /api/v1/trust-payments   trust.withdraw  { ledgerId, amount, paidOn, paymentForm (cheque|eft), payeeName,
 *                                                     reference, purpose, authorityId, invoiceId? }
 *                                                     header Idempotency-Key: a repeat answers 200 with the first
 *
 * With invoiceId the payment settles that invoice: an office payment is
 * recorded against it in the same transaction.
 */
component extends="trust.models.TrustHandler" {

	property name="postingService" inject="TrustPostingService@trust";

	variables.permissions = {
		"create" : "trust.withdraw"
	};

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "ledgerId", "amount", "paidOn", "paymentForm", "payeeName", "reference", "purpose", "authorityId" ] ) ) {
			return;
		}

		return posted( event, prc, () => postingService.payment( prc.currentFirm.getId(), currentUser( prc ), rc, idempotencyKey( event ) ) );
	}

}
