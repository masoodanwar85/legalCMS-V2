/** Each time an invoice was emailed. Never deleted. See InvoiceDeliveryService. */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "invoice_emails";
	variables.ORDER_BY = [ "created_at" ];
	variables.FIELDS   = [
		{ column : "invoice_id",      key : "invoiceId",    type : "id" },
		{ column : "sent_to",         key : "sentTo",       type : "string" },
		{ column : "copied_to",       key : "copiedTo",     type : "string" },
		{ column : "reply_to",        key : "replyTo",      type : "string" },
		{ column : "subject",         key : "subject",      type : "string" },
		{ column : "body",            key : "body",         type : "string" },
		{ column : "status",          key : "status",       type : "string" },
		{ column : "file_name",       key : "fileName",     type : "string" },
		{ column : "stored_file_id",  key : "storedFileId", type : "id" },
		{ column : "send_key",        key : "sendKey",      type : "string" },
		{ column : "sent_by_user_id", key : "sentByUserId", type : "id" },
		{ column : "sent_by_name",    key : "sentByName",   type : "string" }
	];

	/** An invoice's emails, oldest first, as the API shows them. */
	array function forInvoice( required numeric firmId, required numeric invoiceId ){
		var found = [];

		for ( var row in listForFirm( arguments.firmId, 0, 0, { "invoice_id" : arguments.invoiceId } ) ) {
			found.append( shown( row ) );
		}

		return found;
	}

	/** The email this Idempotency-Key already sent, or {}. */
	struct function findByKey( required numeric firmId, required string sendKey ){
		var rows = listForFirm( arguments.firmId, 1, 0, { "send_key" : arguments.sendKey } );

		return rows.isEmpty() ? {} : rows[ 1 ];
	}

	/** Without the key a repeat is recognised by, or where the file is kept. */
	struct function shown( required struct record ){
		var copy = duplicate( arguments.record );

		structDelete( copy, "sendKey" );
		structDelete( copy, "storedFileId" );

		return copy;
	}

}
