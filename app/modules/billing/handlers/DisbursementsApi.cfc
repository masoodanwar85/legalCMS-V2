/**
 * Disbursements.
 *
 *     GET   /api/v1/disbursements[?matterId=&state=&page=]   billing.view
 *           state: unbilled, reserved, billed, written_off, not_billable (paid from trust or by the client)
 *     GET   /api/v1/disbursements/:id             billing.view    with its receipts
 *     POST  /api/v1/disbursements                 billing.manage  { matterId, incurredOn, description, amountExGst,
 *                                                                   paidFrom (firm, trust, client), supplier?,
 *                                                                   taxCode? (gst, gst_free), gstAmount? }
 *     PATCH /api/v1/disbursements/:id             billing.manage  any of those but the matter, version?  unbilled only
 *     POST  /api/v1/disbursements/:id/writeoff    billing.manage  { reason, version? }
 *     POST  /api/v1/disbursements/:id/attach      billing.manage  { documentId }  a document of the same matter
 */
component extends="billing.models.BillingHandler" {

	property name="disbursementService" inject="DisbursementService@billing";

	variables.permissions = {
		"index"    : "billing.view",
		"show"     : "billing.view",
		"create"   : "billing.manage",
		"update"   : "billing.manage",
		"writeOff" : "billing.manage",
		"attach"   : "billing.manage"
	};

	function index( event, rc, prc ){
		var firmId = prc.currentFirm.getId();
		var viewer = currentUser( prc );

		try {
			var page = readPage( rc, disbursementService.count( firmId, viewer, rc ) );

			return respondPaged( event, disbursementService.list( firmId, viewer, rc, page.perPage, page.offset ), page );
		} catch ( any e ) {
			return failFromException( event, e );
		}
	}

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such disbursement." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId", "incurredOn", "description", "amountExGst", "paidFrom" ] ) ) {
			return;
		}

		return created( event, prc, "disbursement", () => disbursementService.create( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		return change( event, rc, prc, "disbursement", "No such disbursement.", before, () => disbursementService.update(
			prc.currentFirm.getId(),
			currentUser( prc ),
			before.id,
			before.version,
			rc
		) );
	}

	function writeOff( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "reason" ] ) ) {
			return;
		}

		return change( event, rc, prc, "disbursement", "No such disbursement.", before, () => disbursementService.writeOff(
			prc.currentFirm.getId(),
			currentUser( prc ),
			before.id,
			before.version,
			rc
		) );
	}

	function attach( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "documentId" ] ) ) {
			return;
		}

		return change( event, rc, prc, "disbursement", "No such disbursement.", before, () => disbursementService.attach(
			prc.currentFirm.getId(),
			currentUser( prc ),
			before.id,
			rc
		) );
	}

	private struct function findInFirm( rc, prc ){
		return disbursementService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );
	}

}
