/**
 * An estate's account as a PDF, made when asked for.
 *
 *     GET /api/v1/estate-account-pdfs/:id   estates.view   the PDF, as an attachment   ?entitlementId=
 *
 * `:id` is the estate's. With `entitlementId`, the copy for that beneficiary,
 * which names no other.
 */
component extends="billing.models.BillingHandler" {

	property name="accountPrint" inject="EstateAccountPrint@estates";

	variables.permissions = { "show" : "estates.view" };

	function show( event, rc, prc ){
		var file = {};

		try {
			file = accountPrint.pdf( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		if ( file.isEmpty() ) {
			return fail( event, 404, "not_found", "No such estate." );
		}

		event.setHTTPHeader( name = "Content-Disposition", value = "attachment; filename=""#file.name#""" );
		event.renderData( type = "PDF", data = file.bytes );
	}

}
