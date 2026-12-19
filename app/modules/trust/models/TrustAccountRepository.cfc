/** The law practice's trust accounts. See TrustAccountService. */
component singleton extends="trust.models.TrustRepository" {

	variables.TABLE    = "trust_accounts";
	variables.ORDER_BY = [ "account_name" ];
	variables.FIELDS   = [
		{ column : "account_kind",       key : "accountKind",     type : "string" },
		{ column : "account_name",       key : "accountName",     type : "string" },
		{ column : "institution_name",   key : "institutionName", type : "string" },
		{ column : "bsb",                key : "bsb",             type : "string" },
		{ column : "account_number",     key : "accountNumber",   type : "string" },
		{ column : "opened_on",          key : "openedOn",        type : "date" },
		{ column : "closed_on",          key : "closedOn",        type : "date" },
		{ column : "status",             key : "status",          type : "string" },
		{ column : "note",               key : "note",            type : "string" },
		{ column : "created_by_user_id", key : "createdByUserId", type : "id" },
		{ column : "created_by_name",    key : "createdByName",   type : "string" }
	];

}
