/**
 * A matter's billing at a glance.
 *
 *     GET /api/v1/matter-billing/:id   billing.view   :id is the matter's id
 *
 * Its estimate and how much of it is used, the costs agreement and charging
 * rule in force, unbilled time and disbursements, and what has been billed,
 * paid, credited and is still owed.
 */
component extends="billing.models.BillingHandler" {

	property name="invoiceService" inject="InvoiceService@billing";

	variables.permissions = {
		"show" : "billing.view"
	};

	function show( event, rc, prc ){
		return read( event, () => invoiceService.summary( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) ) );
	}

}
