/** Records that costs were disclosed on a matter. See CostsService. */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "cost_disclosures";
	variables.ORDER_BY = [ "disclosed_on" ];
	variables.FIELDS   = [
		{ column : "matter_id",          key : "matterId",        type : "id" },
		{ column : "disclosed_on",       key : "disclosedOn",     type : "date" },
		{ column : "method",             key : "disclosureMethod", type : "string" },
		{ column : "recipient_name",     key : "recipientName",   type : "string" },
		{ column : "cost_estimate_id",   key : "costEstimateId",  type : "id" },
		{ column : "document_id",        key : "documentId",      type : "id" },
		{ column : "summary",            key : "summary",         type : "string" },
		{ column : "created_by_user_id", key : "createdByUserId", type : "id" },
		{ column : "created_by_name",    key : "createdByName",   type : "string" }
	];

}
