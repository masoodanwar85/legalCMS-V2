/**
 * What clients owe the firm, for the dashboard.
 *
 *     GET /api/v1/invoice-totals   billing.view
 *         { today, count, outstanding, overdueCount, overdue }
 *
 * Counts only invoices on matters the user may see, the same ones
 * `GET /invoices?unpaid=true` lists. Overdue: due before today.
 */
component extends="billing.models.BillingHandler" {

	property name="invoiceService" inject="InvoiceService@billing";

	variables.permissions = { "index" : "billing.view" };

	function index( event, rc, prc ){
		return read( event, () => invoiceService.unpaidTotals( prc.currentFirm.getId(), currentUser( prc ) ) );
	}

}
