/** Credit notes against issued invoices. Never edited or deleted. See InvoiceService. */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "credit_notes";
	variables.ORDER_BY = [ "created_at" ];
	variables.FIELDS   = [
		{ column : "invoice_id",         key : "invoiceId",       type : "id" },
		{ column : "credit_number",      key : "creditNumber",    type : "string" },
		{ column : "issued_on",          key : "issuedOn",        type : "date" },
		{ column : "amount_ex_gst",      key : "amountExGst",     type : "money" },
		{ column : "gst_amount",         key : "gstAmount",       type : "money" },
		{ column : "total",              key : "total",           type : "money" },
		{ column : "reason",             key : "reason",          type : "string" },
		{ column : "created_by_user_id", key : "createdByUserId", type : "id" },
		{ column : "created_by_name",    key : "createdByName",   type : "string" }
	];

	array function forInvoice( required numeric firmId, required numeric invoiceId ){
		return listForFirm( arguments.firmId, 0, 0, { "invoice_id" : arguments.invoiceId } );
	}

}
