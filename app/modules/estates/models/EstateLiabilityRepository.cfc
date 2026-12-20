/** What the estate owes, or is said to owe. */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "estate_liabilities";
	variables.ORDER_BY = [ "created_at" ];
	variables.FIELDS   = [
		{ column : "estate_id",     key : "estateId",     type : "id" },
		{ column : "creditor_name", key : "creditorName", type : "string" },
		{ column : "description",   key : "description",  type : "string" },
		{ column : "amount",        key : "amount",       type : "money" },
		{ column : "status",        key : "status",       type : "string" },
		{ column : "note",          key : "note",         type : "string" }
	];

}
