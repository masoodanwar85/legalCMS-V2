/**
 * The PDF an email carried, exactly as it was sent.
 *
 *     GET /api/v1/invoice-email-files/:id   billing.view   the PDF, as an attachment
 *
 * `:id` comes from an invoice's `emails[]`. Another firm's, or one on a matter
 * behind a wall, answers 404.
 */
component extends="documents.models.UploadApiHandler" {

	property name="delivery" inject="InvoiceDeliveryService@billing";

	variables.permissions = { "show" : "billing.view" };

	function show( event, rc, prc ){
		var file = {};
		var id   = structKeyExists( rc, "id" ) && reFind( "^[0-9]{1,18}$", rc.id ) ? val( rc.id ) : 0;

		try {
			file = delivery.openSent( prc.currentFirm.getId(), { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() }, id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		if ( file.isEmpty() ) {
			return fail( event, 404, "not_found", "No such file." );
		}

		return sendAttachment( event, file );
	}

}
