/** The receipts and tax invoices behind a disbursement. See DisbursementService. */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "disbursement_documents";
	variables.ORDER_BY = [ "created_at" ];
	variables.FIELDS   = [
		{ column : "disbursement_id", key : "disbursementId", type : "id" },
		{ column : "document_id",     key : "documentId",     type : "id" }
	];

	/** Links with the document's title. */
	array function forDisbursement( required numeric firmId, required numeric disbursementId ){
		var found = [];

		for ( var row in queryExecute(
			"SELECT dd.id, dd.document_id, doc.title
			 FROM disbursement_documents dd
			 JOIN documents doc ON doc.id = dd.document_id AND doc.firm_id = dd.firm_id
			 WHERE dd.firm_id = :firmId AND dd.disbursement_id = :disbursementId
			 ORDER BY dd.id",
			{
				firmId         : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				disbursementId : { value : arguments.disbursementId, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		) ) {
			found.append( {
				"id"         : javacast( "long", row.id ),
				"documentId" : javacast( "long", row.document_id ),
				"title"      : row.title
			} );
		}

		return found;
	}

}
