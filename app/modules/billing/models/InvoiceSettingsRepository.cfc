/** What a firm prints on its invoices: at most one row per firm. See InvoiceSettingsService. */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "invoice_settings";
	variables.ORDER_BY = [ "id" ];
	variables.FIELDS   = [
		{ column : "legal_name",      key : "legalName",      type : "string" },
		{ column : "abn",             key : "abn",            type : "string" },
		{ column : "heading",         key : "heading",        type : "string" },
		{ column : "payment_details", key : "paymentDetails", type : "string" },
		{ column : "closing_text",    key : "closingText",    type : "string" }
	];

	/** The firm's row, or {} before it has saved any. */
	struct function findForFirm( required numeric firmId ){
		var rows = listForFirm( arguments.firmId, 1 );

		return rows.isEmpty() ? {} : rows[ 1 ];
	}

}
