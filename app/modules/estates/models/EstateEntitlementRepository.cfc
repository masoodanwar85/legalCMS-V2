/** Who is entitled to what, and who checked it. */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "estate_entitlements";
	variables.ORDER_BY = [ "created_at" ];
	variables.FIELDS   = [
		{ column : "estate_id",           key : "estateId",         type : "id" },
		{ column : "contact_id",          key : "contactId",        type : "id" },
		{ column : "beneficiary_name",    key : "beneficiaryName",  type : "string" },
		{ column : "entitlement",         key : "entitlement",      type : "string" },
		{ column : "basis",               key : "basis",            type : "string" },
		{ column : "source_note",         key : "sourceNote",       type : "string" },
		{ column : "verified_at",         key : "verifiedAt",       type : "datetime" },
		{ column : "verified_by_user_id", key : "verifiedByUserId", type : "id" },
		{ column : "verified_by_name",    key : "verifiedByName",   type : "string" }
	];

}
