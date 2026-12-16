/** How a matter is charged, each rule from a date. Never edited. See CostsService. */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "charging_rules";
	variables.ORDER_BY = [ "effective_from" ];
	variables.FIELDS   = [
		{ column : "matter_id",            key : "matterId",           type : "id" },
		{ column : "effective_from",       key : "effectiveFrom",      type : "date" },
		{ column : "basis",                key : "basis",              type : "string" },
		{ column : "billing_unit_minutes", key : "billingUnitMinutes", type : "int" },
		{ column : "hourly_rate",          key : "hourlyRate",         type : "money" },
		{ column : "fixed_fee_amount",     key : "fixedFeeAmount",     type : "money" },
		{ column : "note",                 key : "note",               type : "string" },
		{ column : "created_by_user_id",   key : "createdByUserId",    type : "id" },
		{ column : "created_by_name",      key : "createdByName",      type : "string" }
	];

}
