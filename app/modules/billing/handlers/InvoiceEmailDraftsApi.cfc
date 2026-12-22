/**
 * What an email of an invoice would say, for the sender to check and change.
 *
 *     GET /api/v1/invoice-email-drafts/:id   billing.issue
 *         { invoiceId, to, addresses[], subject, body, fileName, canSend }
 *
 * `:id` is the invoice's. Nothing is sent or saved. Sending is
 * `POST /api/v1/invoices/:id/email`.
 */
component extends="billing.models.BillingHandler" {

	property name="delivery" inject="InvoiceDeliveryService@billing";

	variables.permissions = { "show" : "billing.issue" };

	function show( event, rc, prc ){
		var found = {};

		try {
			found = delivery.compose( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such invoice." );
		}

		return respond( event = event, data = found );
	}

}
