/** The debits and credits of estate journals. Insert-only. */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "estate_journal_lines";
	variables.ORDER_BY = [ "id" ];
	variables.FIELDS   = [
		{ column : "journal_id", key : "journalId", type : "id" },
		{ column : "account",    key : "account",   type : "string" },
		{ column : "debit",      key : "debit",     type : "money" },
		{ column : "credit",     key : "credit",    type : "money" }
	];

}
