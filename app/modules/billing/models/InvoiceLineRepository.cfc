/** What an invoice charges. Changed only while the invoice is a draft. See InvoiceService. */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "invoice_lines";
	variables.ORDER_BY = [ "created_at" ];
	variables.FIELDS   = [
		{ column : "invoice_id",    key : "invoiceId",   type : "id" },
		{ column : "kind",          key : "kind",        type : "string" },
		{ column : "description",   key : "description", type : "string" },
		{ column : "work_date",     key : "workDate",    type : "date" },
		{ column : "minutes",       key : "minutes",     type : "int" },
		{ column : "amount_ex_gst", key : "amountExGst", type : "money" },
		{ column : "tax_code",      key : "taxCode",     type : "string" },
		{ column : "gst_amount",    key : "gstAmount",   type : "money" }
	];

	/** Lines in the order they were added, each with the time entry or disbursement it bills. */
	array function forInvoice( required numeric firmId, required numeric invoiceId ){
		var found = [];

		for ( var row in queryExecute(
			"SELECT l.id, l.invoice_id, l.kind, l.description, l.work_date, l.minutes, l.amount_ex_gst, l.tax_code,
			        l.gst_amount, l.version, l.created_at, l.updated_at,
			        ta.time_entry_id, da.disbursement_id
			 FROM invoice_lines l
			 LEFT JOIN invoice_time_allocations ta ON ta.invoice_line_id = l.id AND ta.firm_id = l.firm_id
			 LEFT JOIN invoice_disbursement_allocations da ON da.invoice_line_id = l.id AND da.firm_id = l.firm_id
			 WHERE l.firm_id = :firmId AND l.invoice_id = :invoiceId
			 ORDER BY l.id",
			{
				firmId    : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				invoiceId : { value : arguments.invoiceId, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		) ) {
			var record = toRecord( row );

			record[ "timeEntryId" ]    = len( textOf( row, "time_entry_id" ) ) ? javacast( "long", row.time_entry_id ) : "";
			record[ "disbursementId" ] = len( textOf( row, "disbursement_id" ) ) ? javacast( "long", row.disbursement_id ) : "";
			found.append( record );
		}

		return found;
	}

}
