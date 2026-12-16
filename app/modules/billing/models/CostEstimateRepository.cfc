/** Each estimate of a matter's legal costs, numbered. Never edited. See CostsService. */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "cost_estimates";
	variables.ORDER_BY = [ "version_number" ];
	variables.FIELDS   = [
		{ column : "matter_id",          key : "matterId",        type : "id" },
		{ column : "version_number",     key : "versionNumber",   type : "int" },
		{ column : "amount_ex_gst",      key : "amountExGst",     type : "money" },
		{ column : "basis",              key : "basis",           type : "string" },
		{ column : "provided_on",        key : "providedOn",      type : "date" },
		{ column : "created_by_user_id", key : "createdByUserId", type : "id" },
		{ column : "created_by_name",    key : "createdByName",   type : "string" }
	];

	/** The matter's latest estimate, or {}. */
	struct function latestFor( required numeric firmId, required numeric matterId ){
		var all = forMatter( arguments.firmId, arguments.matterId );

		return all.isEmpty() ? {} : all[ all.len() ];
	}

}
