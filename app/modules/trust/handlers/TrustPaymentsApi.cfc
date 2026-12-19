/**
 * Money paid out of trust by cheque or EFT (Uniform Law s 144, Uniform General Rules rr 42 and 43).
 * One person prepares a payment; another authorises it, and only then is it posted.
 *
 *     GET  /api/v1/trust-payments[?status=&ledgerId=&page=]   trust.view      newest first
 *     GET  /api/v1/trust-payments/:id                         trust.view
 *     POST /api/v1/trust-payments                 trust.withdraw  { ledgerId, amount, paidOn, paymentForm (cheque|eft), payeeName,
 *                                                                   reference, purpose, authorityId, invoiceId? }
 *                                                                   header Idempotency-Key: a repeat answers 200 with the first
 *     POST /api/v1/trust-payments/:id/authorise   trust.withdraw  { version }  not by the preparer, unless the firm allows it
 *                                                                   (trust-settings); answers with the transaction
 *     POST /api/v1/trust-payments/:id/reject      trust.withdraw  { reason, version }
 *
 * With invoiceId the payment settles that invoice: an office payment is
 * recorded against it when the payment is authorised. Authorising takes no
 * Idempotency-Key: a payment can be authorised once, under the key it was
 * prepared with, and a repeat by the same person answers 200 with the posting.
 */
component extends="trust.models.TrustHandler" {

	property name="paymentService" inject="TrustPaymentService@trust";

	variables.permissions = {
		"index"     : "trust.view",
		"show"      : "trust.view",
		"create"    : "trust.withdraw",
		"authorise" : "trust.withdraw",
		"reject"    : "trust.withdraw"
	};

	function index( event, rc, prc ){
		var firmId = prc.currentFirm.getId();

		try {
			var page = readPage( rc, paymentService.count( firmId, currentUser( prc ), rc ) );

			return respondPaged( event, paymentService.list( firmId, currentUser( prc ), rc, page.perPage, page.offset ), page );
		} catch ( any e ) {
			return failFromException( event, e );
		}
	}

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such trust payment." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "ledgerId", "amount", "paidOn", "paymentForm", "payeeName", "reference", "purpose", "authorityId" ] ) ) {
			return;
		}

		var outcome = {};

		try {
			outcome = paymentService.prepare( prc.currentFirm.getId(), currentUser( prc ), rc, idempotencyKey( event ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		if ( outcome.repeated ) {
			return respond( event = event, data = outcome.request );
		}

		recordChange( prc, "create", "trust_payment_request", outcome.request.id, {}, outcome.request );

		return respond( event = event, data = outcome.request, statusCode = 201 );
	}

	function authorise( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such trust payment." );
		}

		if ( refuseMissing( event, rc, [ "version" ] ) ) {
			return;
		}

		// Once decided, a repeat answers with the posting, so the version is checked only while it waits.
		if ( before.status == "pending" && refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		return posted( event, () => paymentService.authorise( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, auditor( prc ) ) );
	}

	function reject( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "reason" ] ) ) {
			return;
		}

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "trust_payment_request",
			missingMessage  = "No such trust payment.",
			before          = before,
			work            = () => paymentService.reject( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

	private struct function findInFirm( rc, prc ){
		return paymentService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );
	}

}
