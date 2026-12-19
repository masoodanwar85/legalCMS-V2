/** Trust account statements given, as they were given. See TrustAccountService. */
component singleton extends="trust.models.TrustRepository" {

	variables.TABLE    = "trust_statements";
	variables.ORDER_BY = [ "issued_on" ];
	variables.FIELDS   = [
		{ column : "ledger_id",          key : "ledgerId",        type : "id" },
		{ column : "period_from",        key : "periodFrom",      type : "date" },
		{ column : "period_to",          key : "periodTo",        type : "date" },
		{ column : "reason",             key : "reason",          type : "string" },
		{ column : "issued_on",          key : "issuedOn",        type : "date" },
		{ column : "sent_to_name",       key : "sentToName",      type : "string" },
		{ column : "opening_balance",    key : "openingBalance",  type : "money" },
		{ column : "closing_balance",    key : "closingBalance",  type : "money" },
		{ column : "entry_count",        key : "entryCount",      type : "int" },
		{ column : "created_by_user_id", key : "createdByUserId", type : "id" },
		{ column : "created_by_name",    key : "createdByName",   type : "string" }
	];

}
