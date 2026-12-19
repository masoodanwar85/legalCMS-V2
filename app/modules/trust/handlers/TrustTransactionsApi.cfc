/**
 * The trust cash books: every receipt, payment and transfer, never deleted.
 *
 *     GET  /api/v1/trust-transactions[?trustAccountId=&ledgerId=&kind=&from=&to=&page=]   trust.view
 *     GET  /api/v1/trust-transactions/:id           trust.view      with its ledger entries
 *     POST /api/v1/trust-transactions/:id/reverse   trust.withdraw  { reason, reversedOn?, version }
 *                                                                     header Idempotency-Key
 *
 * A mistake is corrected by a reversing transaction, recorded separately
 * (Uniform General Rules r 40(2)(e)), never by editing the original.
 */
component extends="trust.models.TrustHandler" {

	property name="postingService" inject="TrustPostingService@trust";

	variables.permissions = {
		"index"   : "trust.view",
		"show"    : "trust.view",
		"reverse" : "trust.withdraw"
	};

	function index( event, rc, prc ){
		var firmId = prc.currentFirm.getId();

		try {
			var page = readPage( rc, postingService.count( firmId, currentUser( prc ), rc ) );

			return respondPaged( event, postingService.list( firmId, currentUser( prc ), rc, page.perPage, page.offset ), page );
		} catch ( any e ) {
			return failFromException( event, e );
		}
	}

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such trust transaction." );
		}

		return respond( event = event, data = found );
	}

	function reverse( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such trust transaction." );
		}

		if ( refuseMissing( event, rc, [ "reason", "version" ] ) ) {
			return;
		}

		// Once reversed, a repeat of the same request answers with the first
		// reversal, so the version is checked only while it is still posted.
		if ( before.status == "posted" && refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		return posted( event, () => postingService.reverse(
			prc.currentFirm.getId(),
			currentUser( prc ),
			before.id,
			before.version,
			rc,
			idempotencyKey( event ),
			auditor( prc )
		) );
	}

	private struct function findInFirm( rc, prc ){
		return postingService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );
	}

}
