/**
 * Invoices and credit notes.
 *
 *     GET    /api/v1/invoices[?matterId=&status=&unpaid=&page=]   billing.view
 *     GET    /api/v1/invoices/:id              billing.view    with lines, credit notes, payments and emails
 *     POST   /api/v1/invoices                  billing.manage  { matterId, billToClientId?, dueOn?, notes?,
 *                                                               includeUnbilled? or timeEntryIds?, disbursementIds? }  a draft
 *     PATCH  /api/v1/invoices/:id              billing.manage  dueOn, notes, billToClientId (any), version?  a draft only
 *     DELETE /api/v1/invoices/:id              billing.manage  a draft only; frees its charges
 *     POST   /api/v1/invoices/:id/charge       billing.manage  { timeEntryIds?, disbursementIds? }
 *     POST   /api/v1/invoices/:id/line         billing.manage  { description, amountExGst, kind? (fee, other), taxCode? }
 *     POST   /api/v1/invoices/:id/dropline     billing.manage  { lineId }
 *     POST   /api/v1/invoices/:id/issue        billing.issue   { version, dueOn? }  header Idempotency-Key
 *     POST   /api/v1/invoices/:id/credit       billing.issue   { amount (including GST), reason }
 *     POST   /api/v1/invoices/:id/email        billing.issue   { to, cc?, subject, body }  header Idempotency-Key; the email made, with its `status`
 *
 * An issued invoice never changes and is never deleted. A charge is on one
 * invoice at most: a second invoice taking it is refused with 409.
 */
component extends="billing.models.BillingHandler" {

	property name="invoiceService" inject="InvoiceService@billing";
	property name="delivery"       inject="InvoiceDeliveryService@billing";

	variables.permissions = {
		"index"    : "billing.view",
		"show"     : "billing.view",
		"create"   : "billing.manage",
		"update"   : "billing.manage",
		"remove"   : "billing.manage",
		"charge"   : "billing.manage",
		"line"     : "billing.manage",
		"dropline" : "billing.manage",
		"issue"    : "billing.issue",
		"credit"   : "billing.issue",
		"email"    : "billing.issue"
	};

	function index( event, rc, prc ){
		var firmId = prc.currentFirm.getId();
		var viewer = currentUser( prc );

		try {
			var page = readPage( rc, invoiceService.count( firmId, viewer, rc ) );

			return respondPaged( event, invoiceService.list( firmId, viewer, rc, page.perPage, page.offset ), page );
		} catch ( any e ) {
			return failFromException( event, e );
		}
	}

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such invoice." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId" ] ) ) {
			return;
		}

		return created( event, prc, "invoice", () => invoiceService.create( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		return change( event, rc, prc, "invoice", "No such invoice.", before, () => invoiceService.update(
			prc.currentFirm.getId(),
			currentUser( prc ),
			before.id,
			before.version,
			rc
		) );
	}

	function remove( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such invoice." );
		}

		try {
			invoiceService.discard( prc.currentFirm.getId(), currentUser( prc ), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "invoice", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	function charge( event, rc, prc ){
		var before = findInFirm( rc, prc );

		return change( event, rc, prc, "invoice", "No such invoice.", before, () => invoiceService.charge(
			prc.currentFirm.getId(),
			currentUser( prc ),
			before.id,
			rc
		) );
	}

	function line( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "description", "amountExGst" ] ) ) {
			return;
		}

		return change( event, rc, prc, "invoice", "No such invoice.", before, () => invoiceService.addLine(
			prc.currentFirm.getId(),
			currentUser( prc ),
			before.id,
			rc
		) );
	}

	function dropline( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "lineId" ] ) ) {
			return;
		}

		return change( event, rc, prc, "invoice", "No such invoice.", before, () => invoiceService.removeLine(
			prc.currentFirm.getId(),
			currentUser( prc ),
			before.id,
			rc
		) );
	}

	/**
	 * The version is required: the issuer attests to the invoice as they saw
	 * it. A repeat with the same Idempotency-Key answers 200 with the invoice
	 * as first issued and logs nothing new.
	 */
	function issue( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such invoice." );
		}

		if ( refuseMissing( event, rc, [ "version" ] ) ) {
			return;
		}

		var outcome = {};

		try {
			outcome = invoiceService.issue(
				prc.currentFirm.getId(),
				currentUser( prc ),
				before.id,
				val( rc.version ),
				idempotencyKey( event ),
				rc,
				auditor( prc )
			);
		} catch ( any e ) {
			return failFromException( event, e );
		}

		return respond( event = event, data = outcome.invoice );
	}

	function credit( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "amount", "reason" ] ) ) {
			return;
		}

		return change(
			event          = event,
			rc             = rc,
			prc            = prc,
			resourceType   = "invoice",
			missingMessage = "No such invoice.",
			before         = before,
			work           = () => invoiceService.credit( prc.currentFirm.getId(), currentUser( prc ), before.id, rc, auditor( prc ) ),
			statusCode     = 201,
			posting        = true
		);
	}

	/**
	 * 201 with the email, whose `status` says whether it went: a send the mail
	 * server refused is on record as `failed`. A repeat with the same
	 * Idempotency-Key answers 200 with the first, and sends and logs nothing.
	 */
	function email( event, rc, prc ){
		if ( findInFirm( rc, prc ).isEmpty() ) {
			return fail( event, 404, "not_found", "No such invoice." );
		}

		if ( refuseMissing( event, rc, [ "to", "subject", "body" ] ) ) {
			return;
		}

		var sender  = currentUser( prc );
		var outcome = {};

		sender[ "email" ] = prc.currentUser.getEmail();

		try {
			outcome = delivery.send( prc.currentFirm.getId(), sender, routeId( rc ), idempotencyKey( event ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		if ( !outcome.repeated ) {
			recordChange( prc, "create", "invoice_email", outcome.email.id, {}, outcome.email );
		}

		return respond( event = event, data = outcome.email, statusCode = outcome.repeated ? 200 : 201 );
	}

	private struct function findInFirm( rc, prc ){
		return invoiceService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );
	}

}
