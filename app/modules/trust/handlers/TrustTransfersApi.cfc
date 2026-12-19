/**
 * Money moved between two ledgers of one trust account (Uniform General Rules r 46).
 *
 *     POST /api/v1/trust-transfers   trust.withdraw  { fromLedgerId, toLedgerId, amount, transferredOn, purpose, authorityId }
 *                                                      header Idempotency-Key: a repeat answers 200 with the first
 */
component extends="trust.models.TrustHandler" {

	property name="postingService" inject="TrustPostingService@trust";

	variables.permissions = {
		"create" : "trust.withdraw"
	};

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "fromLedgerId", "toLedgerId", "amount", "transferredOn", "purpose", "authorityId" ] ) ) {
			return;
		}

		return posted( event, () => postingService.transfer( prc.currentFirm.getId(), currentUser( prc ), rc, idempotencyKey( event ), auditor( prc ) ) );
	}

}
