/** What each trust transaction does to each ledger. Insert only. See TrustPostingService. */
component singleton extends="trust.models.TrustRepository" {

	variables.TABLE    = "trust_entries";
	variables.ORDER_BY = [ "id" ];
	variables.FIELDS   = [
		{ column : "transaction_id", key : "transactionId", type : "id" },
		{ column : "ledger_id",      key : "ledgerId",      type : "id" },
		{ column : "amount",         key : "amount",        type : "money" }
	];

}
