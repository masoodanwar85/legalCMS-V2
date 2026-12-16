/**
 * Which disbursement an invoice line bills. `disbursement_id` is unique: a
 * disbursement is recovered once.
 */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "invoice_disbursement_allocations";
	variables.ORDER_BY = [ "created_at" ];
	variables.FIELDS   = [
		{ column : "invoice_id",      key : "invoiceId",      type : "id" },
		{ column : "invoice_line_id", key : "invoiceLineId",  type : "id" },
		{ column : "disbursement_id", key : "disbursementId", type : "id" },
		{ column : "amount",          key : "amount",         type : "money" }
	];

}
