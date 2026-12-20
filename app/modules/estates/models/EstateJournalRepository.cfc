/**
 * Money in and out of estates. Rows are never edited except to mark one reversed.
 * Balances are always worked out from the lines. See EstateJournalService.
 */
component singleton extends="billing.models.BillingRepository" {

	property name="money" inject="Money@billing";

	variables.TABLE    = "estate_journals";
	variables.ORDER_BY = [ "journal_number" ];
	variables.FIELDS   = [
		{ column : "estate_id",            key : "estateId",           type : "id" },
		{ column : "journal_number",       key : "journalNumber",      type : "int" },
		{ column : "kind",                 key : "kind",               type : "string" },
		{ column : "journal_date",         key : "journalDate",        type : "date" },
		{ column : "amount",               key : "amount",             type : "money" },
		{ column : "counterparty_name",    key : "counterpartyName",   type : "string" },
		{ column : "description",          key : "description",        type : "string" },
		{ column : "reference",            key : "reference",          type : "string" },
		{ column : "asset_id",             key : "assetId",            type : "id" },
		{ column : "liability_id",         key : "liabilityId",        type : "id" },
		{ column : "entitlement_id",       key : "entitlementId",      type : "id" },
		{ column : "distribution_line_id", key : "distributionLineId", type : "id" },
		{ column : "reverses_id",          key : "reversesId",         type : "id" },
		{ column : "status",               key : "status",             type : "string" },
		{ column : "idempotency_key",      key : "idempotencyKey",     type : "string" },
		{ column : "posted_by_user_id",    key : "postedByUserId",     type : "id" },
		{ column : "posted_by_name",       key : "postedByName",       type : "string" }
	];

	variables.ACCOUNTS = [ "cash", "assets", "income", "expenses", "liabilities", "distributions" ];

	/** Debits less credits of every account, as text: cash in hand is `cash`. */
	struct function balances( required numeric firmId, required numeric estateId ){
		var found = {};

		for ( var account in variables.ACCOUNTS ) {
			found[ account ] = "0.00";
		}

		for ( var row in queryExecute(
			"SELECT l.account, SUM( l.debit - l.credit ) AS balance
			 FROM estate_journal_lines l
			 JOIN estate_journals j ON j.id = l.journal_id AND j.firm_id = l.firm_id
			 WHERE j.firm_id = :firmId AND j.estate_id = :estateId
			 GROUP BY l.account",
			idParams( arguments.firmId, arguments.estateId ),
			{ returntype : "array" }
		) ) {
			found[ row.account ] = variables.money.add( row.balance, 0 );
		}

		return found;
	}

	/**
	 * The lowest cash stands at the end of a day or of any day after it: what money paid out that day
	 * must not go below, or a back-dated payment would overdraw the estate.
	 */
	string function lowestCashFrom( required numeric firmId, required numeric estateId, required string fromDate ){
		var running = "0.00";
		var lowest  = "";

		for ( var row in queryExecute(
			"SELECT j.journal_date, SUM( l.debit - l.credit ) AS moved
			 FROM estate_journal_lines l
			 JOIN estate_journals j ON j.id = l.journal_id AND j.firm_id = l.firm_id
			 WHERE j.firm_id = :firmId AND j.estate_id = :estateId AND l.account = 'cash'
			 GROUP BY j.journal_date
			 ORDER BY j.journal_date",
			idParams( arguments.firmId, arguments.estateId ),
			{ returntype : "array" }
		) ) {
			var later = compare( dateFormat( row.journal_date, "yyyy-mm-dd" ), arguments.fromDate ) > 0;

			// What is in hand at the end of that day is the first candidate.
			if ( later && !len( lowest ) ) {
				lowest = running;
			}

			running = variables.money.add( running, row.moved );

			if ( later && variables.money.compareAmounts( running, lowest ) < 0 ) {
				lowest = running;
			}
		}

		return len( lowest ) ? lowest : running;
	}

	/** Call while holding the estate's row lock. */
	numeric function nextNumber( required numeric firmId, required numeric estateId ){
		return val( queryExecute(
			"SELECT COALESCE( MAX( journal_number ), 0 ) + 1 AS n FROM estate_journals WHERE estate_id = :estateId AND firm_id = :firmId",
			idParams( arguments.firmId, arguments.estateId )
		).n );
	}

	struct function findByKey( required numeric firmId, required string key ){
		var found = listForFirm( arguments.firmId, 1, 0, { "idempotency_key" : arguments.key } );

		return found.isEmpty() ? {} : found[ 1 ];
	}

	/** Whether any journal, reversed or not, names this row. @column asset_id, liability_id or entitlement_id */
	boolean function names( required numeric firmId, required string column, required numeric id ){
		return !listForFirm( arguments.firmId, 1, 0, { "#arguments.column#" : arguments.id } ).isEmpty();
	}

	private struct function idParams( required numeric firmId, required numeric estateId ){
		return {
			firmId   : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
			estateId : { value : arguments.estateId, cfsqltype : "cf_sql_bigint" }
		};
	}

}
