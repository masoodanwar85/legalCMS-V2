/** Month-end reconciliations, as they were made. See TrustReconciliationService. */
component singleton extends="trust.models.TrustRepository" {

	variables.TABLE    = "trust_reconciliations";
	variables.ORDER_BY = [ "period_end" ];
	variables.FIELDS   = [
		{ column : "trust_account_id",      key : "trustAccountId",      type : "id" },
		{ column : "period_end",            key : "periodEnd",           type : "date" },
		{ column : "statement_balance",     key : "statementBalance",    type : "money" },
		{ column : "outstanding_deposits",  key : "outstandingDeposits", type : "money" },
		{ column : "unpresented_payments",  key : "unpresentedPayments", type : "money" },
		{ column : "other_adjustments",     key : "otherAdjustments",    type : "money" },
		{ column : "adjustments_note",      key : "adjustmentsNote",     type : "string" },
		{ column : "adjusted_bank_balance", key : "adjustedBankBalance", type : "money" },
		{ column : "cash_book_balance",     key : "cashBookBalance",     type : "money" },
		{ column : "ledger_trial_balance",  key : "ledgerTrialBalance",  type : "money" },
		{ column : "ledgers_in_debit",      key : "ledgersInDebit",      type : "int" },
		{ column : "balanced",              key : "balanced",            type : "bool" },
		{ column : "prepared_on",           key : "preparedOn",          type : "date" },
		{ column : "prepared_by_user_id",   key : "preparedByUserId",    type : "id" },
		{ column : "prepared_by_name",      key : "preparedByName",      type : "string" },
		{ column : "reviewed_at",           key : "reviewedAt",          type : "datetime" },
		{ column : "reviewed_by_user_id",   key : "reviewedByUserId",    type : "id" },
		{ column : "reviewed_by_name",      key : "reviewedByName",      type : "string" },
		{ column : "review_note",           key : "reviewNote",          type : "string" }
	];

	/** The latest month end this account has been reconciled to, or "". */
	string function latestPeriodEnd( required numeric firmId, required numeric accountId ){
		var found = queryExecute(
			"SELECT MAX( period_end ) AS last_end FROM trust_reconciliations WHERE trust_account_id = :accountId AND firm_id = :firmId",
			{ accountId : idParam( arguments.accountId ), firmId : idParam( arguments.firmId ) },
			{ returntype : "array" }
		);

		return found.isEmpty() || !isDate( found[ 1 ].last_end ) ? "" : dateFormat( found[ 1 ].last_end, "yyyy-mm-dd" );
	}

	/** Newest first, one account's or every account's. */
	array function search( required numeric firmId, numeric accountId = 0 ){
		var q = variables.query
			.from( variables.TABLE )
			.select( selectColumns() )
			.where( "firm_id", arguments.firmId );

		if ( arguments.accountId > 0 ) {
			q.where( "trust_account_id", arguments.accountId );
		}

		var found = [];

		for ( var row in q.orderBy( "period_end", "desc" ).get() ) {
			found.append( toRecord( row ) );
		}

		return found;
	}

}
