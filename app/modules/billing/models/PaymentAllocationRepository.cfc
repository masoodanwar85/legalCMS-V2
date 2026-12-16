/**
 * How much of a payment settles which invoice. One row per payment and
 * invoice. Kept when a payment is reversed: the reversal takes it out of
 * every balance instead. See PaymentService.
 */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "payment_allocations";
	variables.ORDER_BY = [ "created_at" ];
	variables.FIELDS   = [
		{ column : "payment_id", key : "paymentId", type : "id" },
		{ column : "invoice_id", key : "invoiceId", type : "id" },
		{ column : "amount",     key : "amount",    type : "money" }
	];

	/** A payment's allocations with the invoice number and matter. */
	array function forPayment( required numeric firmId, required numeric paymentId ){
		return withInvoices( arguments.firmId, "payment", arguments.paymentId );
	}

	/** An invoice's allocations with the payment's date, method and status. */
	array function forInvoice( required numeric firmId, required numeric invoiceId ){
		return withInvoices( arguments.firmId, "invoice", arguments.invoiceId );
	}

	/** @owner "payment" or "invoice": whose allocations. */
	private array function withInvoices( required numeric firmId, required string owner, required numeric ownerId ){
		var column = arguments.owner == "invoice" ? "pa.invoice_id" : "pa.payment_id";
		var found  = [];

		for ( var row in queryExecute(
			"SELECT pa.id, pa.payment_id, pa.invoice_id, pa.amount, pa.version, pa.created_at, pa.updated_at,
			        i.invoice_number, i.matter_id, p.received_on, p.method, p.status AS payment_status
			 FROM payment_allocations pa
			 JOIN invoices i ON i.id = pa.invoice_id AND i.firm_id = pa.firm_id
			 JOIN payments p ON p.id = pa.payment_id AND p.firm_id = pa.firm_id
			 WHERE pa.firm_id = :firmId AND #column# = :ownerId
			 ORDER BY pa.id",
			{
				firmId  : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				ownerId : { value : arguments.ownerId, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		) ) {
			var record = toRecord( row );

			record[ "invoiceNumber" ] = textOf( row, "invoice_number" );
			record[ "matterId" ]      = javacast( "long", row.matter_id );
			record[ "receivedOn" ]    = dateFormat( row.received_on, "yyyy-mm-dd" );
			record[ "paymentMethod" ] = row.method;
			record[ "paymentStatus" ] = row.payment_status;
			found.append( record );
		}

		return found;
	}

}
