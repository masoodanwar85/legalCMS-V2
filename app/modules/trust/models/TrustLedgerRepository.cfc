/**
 * Trust ledgers: one for each person in each matter, with the balance worked
 * out from its entries (never stored). See TrustAccountService.
 */
component singleton extends="trust.models.TrustRepository" {

	property name="matters" inject="MatterRepository@matters";
	property name="money"   inject="Money@billing";

	variables.TABLE    = "trust_ledgers";
	variables.ORDER_BY = [ "ledger_number" ];
	variables.FIELDS   = [
		{ column : "trust_account_id",   key : "trustAccountId",    type : "id" },
		{ column : "ledger_number",      key : "ledgerNumber",      type : "int" },
		{ column : "matter_id",          key : "matterId",          type : "id" },
		{ column : "client_id",          key : "clientId",          type : "id" },
		{ column : "person_name",        key : "personName",        type : "string" },
		{ column : "person_address",     key : "personAddress",     type : "string" },
		{ column : "matter_description", key : "matterDescription", type : "string" },
		{ column : "status",             key : "status",            type : "string" },
		{ column : "closed_on",          key : "closedOn",          type : "date" },
		{ column : "created_by_user_id", key : "createdByUserId",   type : "id" },
		{ column : "created_by_name",    key : "createdByName",     type : "string" }
	];

	// "Every entry so far" is every entry dated on or before this.
	variables.FAR_FUTURE = "9999-12-31";

	variables.SELECT = "
		SELECT l.*, m.matter_number, m.title AS matter_title, a.account_name,
		       ( SELECT COALESCE( SUM( e.amount ), 0 ) FROM trust_entries e
		         JOIN trust_transactions x ON x.id = e.transaction_id AND x.firm_id = e.firm_id
		         WHERE e.ledger_id = l.id AND e.firm_id = l.firm_id
		           AND x.transaction_date <= :asOf ) AS balance
		FROM trust_ledgers l
		JOIN matters m ON m.id = l.matter_id AND m.firm_id = l.firm_id
		JOIN trust_accounts a ON a.id = l.trust_account_id AND a.firm_id = l.firm_id ";

	/**
	 * Ledgers the viewer may see, with balances.
	 *
	 * @filters trustAccountId, matterId, status, inDebit (true), nonZero (true),
	 *          asOf (yyyy-mm-dd: balances at the end of that day). Checked by the service.
	 */
	array function search(
		required numeric firmId,
		required numeric viewerId,
		required struct filters,
		numeric limit  = 0,
		numeric offset = 0
	){
		var where = whereFor( arguments.firmId, arguments.viewerId, arguments.filters );
		var sql   = "SELECT * FROM ( " & variables.SELECT & where.sql & " ) found " & having( arguments.filters ) & " ORDER BY found.ledger_number";

		if ( arguments.limit > 0 ) {
			sql &= " LIMIT #int( arguments.limit )# OFFSET #int( arguments.offset )#";
		}

		return shape( queryExecute( sql, where.params, { returntype : "array" } ) );
	}

	numeric function countSearch( required numeric firmId, required numeric viewerId, required struct filters ){
		var where = whereFor( arguments.firmId, arguments.viewerId, arguments.filters );

		return val( queryExecute(
			"SELECT COUNT(*) AS n FROM ( " & variables.SELECT & where.sql & " ) found " & having( arguments.filters ),
			where.params
		).n );
	}

	/** One ledger with its balance now, or {} (any visibility: the service checks the walls). */
	struct function findDetailed( required numeric firmId, required numeric id ){
		var rows = queryExecute(
			variables.SELECT & " WHERE l.firm_id = :firmId AND l.id = :id",
			{ firmId : idParam( arguments.firmId ), id : idParam( arguments.id ), asOf : dateParam( variables.FAR_FUTURE ) },
			{ returntype : "array" }
		);

		return rows.isEmpty() ? {} : shape( rows )[ 1 ];
	}

	/** The ledger's balance from every entry posted so far, as text. */
	string function balanceOf( required numeric firmId, required numeric id ){
		var found = queryExecute(
			"SELECT COALESCE( SUM( amount ), 0 ) AS total FROM trust_entries WHERE ledger_id = :id AND firm_id = :firmId",
			{ firmId : idParam( arguments.firmId ), id : idParam( arguments.id ) }
		);

		return variables.money.add( found.total, 0 );
	}

	/** The balance at the end of the day before `fromDate`. */
	string function balanceBefore( required numeric firmId, required numeric id, required string fromDate ){
		var found = queryExecute(
			"SELECT COALESCE( SUM( e.amount ), 0 ) AS total FROM trust_entries e
			 JOIN trust_transactions x ON x.id = e.transaction_id AND x.firm_id = e.firm_id
			 WHERE e.ledger_id = :id AND e.firm_id = :firmId AND x.transaction_date < :fromDate",
			{ firmId : idParam( arguments.firmId ), id : idParam( arguments.id ), fromDate : dateParam( arguments.fromDate ) }
		);

		return variables.money.add( found.total, 0 );
	}

	/**
	 * The ledger's entries between two dates (either may be ""), oldest
	 * first, each with its transaction and the running balance after it.
	 *
	 * @viewerId  For showing to a user: the purpose of a transfer whose other
	 *            ledger is on a matter they are walled off from is withheld,
	 *            because it can name that matter. 0 to read for our own sums.
	 */
	array function entries(
		required numeric firmId,
		required numeric id,
		string fromDate  = "",
		string toDate    = "",
		numeric viewerId = 0
	){
		var running = len( arguments.fromDate ) ? balanceBefore( arguments.firmId, arguments.id, arguments.fromDate ) : "0.00";
		var found   = [];
		var params  = { firmId : idParam( arguments.firmId ), id : idParam( arguments.id ) };
		var hidden  = "0";

		if ( arguments.viewerId > 0 ) {
			var walls = variables.matters.wallFilter( arguments.viewerId );

			hidden = touchesWalledMatter( walls.sql );
			params.append( walls.params );
		}

		var sql = "
			SELECT #hidden# AS purpose_hidden, e.id AS entry_id, e.amount AS entry_amount, x.id AS transaction_id, x.kind, x.transaction_number,
			       x.transaction_date, x.payment_form, x.counterparty_name, x.counterparty_reference, x.purpose,
			       x.status, x.reverses_id
			FROM trust_entries e
			JOIN trust_transactions x ON x.id = e.transaction_id AND x.firm_id = e.firm_id
			WHERE e.ledger_id = :id AND e.firm_id = :firmId";

		if ( len( arguments.fromDate ) ) {
			sql &= " AND x.transaction_date >= :fromDate";
			params[ "fromDate" ] = dateParam( arguments.fromDate );
		}

		if ( len( arguments.toDate ) ) {
			sql &= " AND x.transaction_date <= :toDate";
			params[ "toDate" ] = dateParam( arguments.toDate );
		}

		for ( var row in queryExecute( sql & " ORDER BY x.transaction_date, x.id, e.id", params, { returntype : "array" } ) ) {
			running = variables.money.add( running, row.entry_amount );
			found.append( {
				"entryId"               : javacast( "long", row.entry_id ),
				"transactionId"         : javacast( "long", row.transaction_id ),
				"kind"                  : row.kind,
				"transactionNumber"     : javacast( "int", row.transaction_number ),
				"transactionDate"       : dateFormat( row.transaction_date, "yyyy-mm-dd" ),
				"paymentForm"           : textOf( row, "payment_form" ),
				"counterpartyName"      : textOf( row, "counterparty_name" ),
				"counterpartyReference" : textOf( row, "counterparty_reference" ),
				"purpose"               : row.purpose_hidden ? "Transfer with a ledger you cannot see" : row.purpose,
				"purposeHidden"         : row.purpose_hidden ? true : false,
				"status"                : row.status,
				"isReversal"            : len( textOf( row, "reverses_id" ) ) > 0,
				"amount"                : variables.money.add( row.entry_amount, 0 ),
				"balance"               : running
			} );
		}

		return found;
	}

	/**
	 * The lowest the ledger's balance stands on or after a date: the balance
	 * the day before, or after any entry from that date on, whichever is
	 * lowest. What a withdrawal dated that day must not go below.
	 */
	string function lowestFrom( required numeric firmId, required numeric id, required string fromDate ){
		var lowest = balanceBefore( arguments.firmId, arguments.id, arguments.fromDate );

		for ( var entry in entries( arguments.firmId, arguments.id, arguments.fromDate, "" ) ) {
			if ( variables.money.compareAmounts( entry.balance, lowest ) < 0 ) {
				lowest = entry.balance;
			}
		}

		return lowest;
	}

	/** The next ledger number in this account. Call while holding the account's row lock. */
	numeric function nextNumber( required numeric firmId, required numeric accountId ){
		return val( queryExecute(
			"SELECT COALESCE( MAX( ledger_number ), 0 ) + 1 AS n FROM trust_ledgers WHERE trust_account_id = :accountId AND firm_id = :firmId",
			{ firmId : idParam( arguments.firmId ), accountId : idParam( arguments.accountId ) }
		).n );
	}

	/** Totals for an account at the end of a day: the trial balance and how many ledgers are in debit. */
	struct function trialBalance( required numeric firmId, required numeric accountId, required string asOf ){
		var rows = queryExecute(
			"SELECT COALESCE( SUM( balance ), 0 ) AS total, COALESCE( SUM( CASE WHEN balance < 0 THEN 1 ELSE 0 END ), 0 ) AS in_debit
			 FROM ( SELECT l.id, ( SELECT COALESCE( SUM( e.amount ), 0 ) FROM trust_entries e
			                       JOIN trust_transactions x ON x.id = e.transaction_id AND x.firm_id = e.firm_id
			                       WHERE e.ledger_id = l.id AND e.firm_id = l.firm_id AND x.transaction_date <= :asOf ) AS balance
			        FROM trust_ledgers l WHERE l.trust_account_id = :accountId AND l.firm_id = :firmId ) balances",
			{ firmId : idParam( arguments.firmId ), accountId : idParam( arguments.accountId ), asOf : dateParam( arguments.asOf ) },
			{ returntype : "array" }
		);

		return { "total" : variables.money.add( rows[ 1 ].total, 0 ), "inDebit" : javacast( "int", rows[ 1 ].in_debit ) };
	}

	/**
	 * Each open account, with what its ledgers on matters this viewer may see
	 * hold now, how many are not at nothing and how many are in debit. An
	 * account with no such ledger is listed at nothing.
	 */
	array function totalsByAccount( required numeric firmId, required numeric viewerId ){
		var where = whereFor( arguments.firmId, arguments.viewerId, {} );
		var found = [];

		for ( var row in queryExecute(
			"SELECT a.id, a.account_name, COALESCE( SUM( b.balance ), 0 ) AS held,
			        COALESCE( SUM( CASE WHEN b.balance <> 0 THEN 1 ELSE 0 END ), 0 ) AS ledgers,
			        COALESCE( SUM( CASE WHEN b.balance < 0 THEN 1 ELSE 0 END ), 0 ) AS in_debit
			 FROM trust_accounts a
			 LEFT JOIN ( #variables.SELECT & where.sql# ) b ON b.trust_account_id = a.id
			 WHERE a.firm_id = :firmId AND a.status = 'open'
			 GROUP BY a.id, a.account_name
			 ORDER BY a.account_name, a.id",
			where.params,
			{ returntype : "array" }
		) ) {
			found.append( {
				"trustAccountId" : javacast( "long", row.id ),
				"accountName"    : row.account_name,
				"held"           : variables.money.add( row.held, 0 ),
				"ledgers"        : javacast( "int", row.ledgers ),
				"inDebit"        : javacast( "int", row.in_debit )
			} );
		}

		return found;
	}

	/** How many of the account's ledgers hold money now (any sign but zero). */
	numeric function nonZeroCount( required numeric firmId, required numeric accountId ){
		return val( queryExecute(
			"SELECT COUNT(*) AS n FROM ( SELECT l.id, ( SELECT COALESCE( SUM( e.amount ), 0 ) FROM trust_entries e
			                                            WHERE e.ledger_id = l.id AND e.firm_id = l.firm_id ) AS balance
			                             FROM trust_ledgers l WHERE l.trust_account_id = :accountId AND l.firm_id = :firmId ) b
			 WHERE b.balance <> 0",
			{ firmId : idParam( arguments.firmId ), accountId : idParam( arguments.accountId ) }
		).n );
	}

	/* ----------------------------------------------------------- internals */

	private struct function whereFor( required numeric firmId, required numeric viewerId, required struct filters ){
		var walls  = variables.matters.wallFilter( arguments.viewerId );
		var sql    = "WHERE l.firm_id = :firmId " & walls.sql;
		var params = walls.params;

		params[ "firmId" ] = idParam( arguments.firmId );
		params[ "asOf" ]   = dateParam( structKeyExists( arguments.filters, "asOf" ) ? arguments.filters.asOf : variables.FAR_FUTURE );

		if ( structKeyExists( arguments.filters, "trustAccountId" ) ) {
			sql &= " AND l.trust_account_id = :accountId";
			params[ "accountId" ] = idParam( arguments.filters.trustAccountId );
		}

		if ( structKeyExists( arguments.filters, "matterId" ) ) {
			sql &= " AND l.matter_id = :matterId";
			params[ "matterId" ] = idParam( arguments.filters.matterId );
		}

		if ( structKeyExists( arguments.filters, "status" ) ) {
			sql &= " AND l.status = :ledgerStatus";
			params[ "ledgerStatus" ] = { value : arguments.filters.status, cfsqltype : "cf_sql_varchar" };
		}

		return { "sql" : sql, "params" : params };
	}

	/** Conditions on the worked-out balance, applied around the inner query. */
	private string function having( required struct filters ){
		if ( structKeyExists( arguments.filters, "inDebit" ) ) {
			return "WHERE found.balance < 0";
		}

		if ( structKeyExists( arguments.filters, "nonZero" ) ) {
			return "WHERE found.balance <> 0";
		}

		return "";
	}

	private array function shape( required array rows ){
		var found = [];

		for ( var row in arguments.rows ) {
			var record = toRecord( row );

			record[ "matterNumber" ] = row.matter_number;
			record[ "matterTitle" ]  = row.matter_title;
			record[ "accountName" ]  = row.account_name;
			record[ "balance" ]      = variables.money.add( row.balance, 0 );
			found.append( record );
		}

		return found;
	}

}
