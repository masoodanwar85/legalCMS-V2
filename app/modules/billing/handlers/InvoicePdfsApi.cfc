/**
 * An invoice as a PDF, made when asked for.
 *
 *     GET /api/v1/invoice-pdfs/:id   billing.view   the PDF, as an attachment
 *
 * `:id` is the invoice's. A draft's PDF says it is a draft.
 */
component extends="billing.models.BillingHandler" {

	property name="delivery" inject="InvoiceDeliveryService@billing";

	variables.permissions = { "show" : "billing.view" };

	function show( event, rc, prc ){
		var file = {};

		try {
			file = delivery.pdf( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		if ( file.isEmpty() ) {
			return fail( event, 404, "not_found", "No such invoice." );
		}

		event.setHTTPHeader( name = "Content-Disposition", value = "attachment; filename=""#file.name#""" );
		event.renderData( type = "PDF", data = file.bytes );
	}

}
