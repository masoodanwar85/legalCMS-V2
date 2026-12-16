/**
 * Which time entry an invoice line bills. `time_entry_id` is unique: a second
 * invoice taking the same entry fails here, whatever the timing.
 */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "invoice_time_allocations";
	variables.ORDER_BY = [ "created_at" ];
	variables.FIELDS   = [
		{ column : "invoice_id",      key : "invoiceId",     type : "id" },
		{ column : "invoice_line_id", key : "invoiceLineId", type : "id" },
		{ column : "time_entry_id",   key : "timeEntryId",   type : "id" },
		{ column : "amount",          key : "amount",        type : "money" }
	];

}
