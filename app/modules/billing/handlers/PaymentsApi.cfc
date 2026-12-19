/**
 * Payments received into the office account.
 *
 *     GET  /api/v1/payments[?status=&unallocated=&page=]   billing.view
 *     GET  /api/v1/payments/:id            billing.view      with its allocations
 *     POST /api/v1/payments                billing.payments  { receivedOn, amount, paymentMethod, reference?, payerClientId?,
 *                                                              payerName?, note?, allocations? [ { invoiceId, amount } ] }
 *                                                              header Idempotency-Key: a repeat answers 200 with the first
 *     POST /api/v1/payments/:id/allocate   billing.payments  { invoiceId, amount }
 *     POST /api/v1/payments/:id/reverse    billing.payments  { reason, version }  never deleted
 */
component extends="billing.models.BillingHandler" {

	property name="paymentService" inject="PaymentService@billing";

	variables.permissions = {
		"index"    : "billing.view",
		"show"     : "billing.view",
		"create"   : "billing.payments",
		"allocate" : "billing.payments",
		"reverse"  : "billing.payments"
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
			return fail( event, 404, "not_found", "No such payment." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "receivedOn", "amount", "paymentMethod" ] ) ) {
			return;
		}

		var outcome = {};

		try {
			outcome = paymentService.create( prc.currentFirm.getId(), currentUser( prc ), rc, idempotencyKey( event ), auditor( prc ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		if ( outcome.repeated ) {
			return respond( event = event, data = outcome.payment );
		}

		return respond( event = event, data = outcome.payment, statusCode = 201 );
	}

	function allocate( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "invoiceId", "amount" ] ) ) {
			return;
		}

		return change(
			event          = event,
			rc             = rc,
			prc            = prc,
			resourceType   = "payment",
			missingMessage = "No such payment.",
			before         = before,
			work           = () => paymentService.allocate( prc.currentFirm.getId(), currentUser( prc ), before.id, rc, auditor( prc ) ),
			posting        = true
		);
	}

	function reverse( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "reason" ] ) ) {
			return;
		}

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "payment",
			missingMessage  = "No such payment.",
			before          = before,
			work            = () => paymentService.reversePayment( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc, auditor( prc ) ),
			versionRequired = true,
			posting         = true
		);
	}

	private struct function findInFirm( rc, prc ){
		return paymentService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );
	}

}
