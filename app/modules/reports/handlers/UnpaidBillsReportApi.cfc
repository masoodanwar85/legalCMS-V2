/**
 * What clients owe, by how long it is overdue.
 *
 *     GET /api/v1/unpaid-bills-report[?file=xlsx]   reports.money
 *         { today, invoiceCount, totals, clients: [ { clientId, clientName, totals, invoices } ] }
 *         totals: { notDue, days1to30, days31to60, days61to90, over90, total }
 *
 * The invoices are the ones `GET /invoices?unpaid=true` lists for this user.
 */
component extends="reports.models.ReportHandler" {

	variables.permissions = { "show" : "reports.money" };

	function show( event, rc, prc ){
		var firmId = prc.currentFirm.getId();
		var viewer = currentUser( prc );

		return answer(
			event,
			rc,
			"unpaid-bills",
			() => reports.unpaidBills( firmId, viewer ),
			( report ) => workbooks.unpaidBills( report )
		);
	}

}
