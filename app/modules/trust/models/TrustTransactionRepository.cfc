/**
 * Receipts, payments and transfers of trust money, each with its entries.
 * Rows are never edited except to mark one reversed. See TrustPostingService.
 */
component singleton extends="trust.models.TrustRepository" {

	property name="matters" inject="MatterRepository@matters";
	property name="money"   inject="Money@billing";

	variables.TABLE    = "trust_transactions";
	variables.ORDER_BY = [ "transaction_date" ];
	variables.FIELDS   = [
		{ column : "trust_account_id",       key : "trustAccountId",        type : "id" },
		{ column : "kind",                   key : "kind",                  type : "string" },
		{ column : "transaction_number",     key : "transactionNumber",     type : "int" },
		{ column : "transaction_date",       key : "transactionDate",       type : "date" },
		{ column : "amount",                 key : "amount",                type : "money" },
		{ column : "payment_form",           key : "paymentForm",           type : "string" },
		{ column : "counterparty_name",      key : "counterpartyName",      type : "string" },
		{ column : "counterparty_reference", key : "counterpartyReference", type : "string" },
		{ column : "drawer_name",            key : "drawerName",            type : "string" },
		{ column : "drawer_bank",            key : "drawerBank",            type : "string" },
		{ column : "drawer_branch",          key : "drawerBranch",          type : "string" },
		{ column : "deposited_on",           key : "depositedOn",           type : "date" },
		{ column : "purpose",                key : "purpose",               type : "string" },
		{ column : "authority_id",           key : "authorityId",           type : "id" },
		{ column : "invoice_id",             key : "invoiceId",             type : "id" },
		{ column : "office_payment_id",      key : "officePaymentId",       type : "id" },
		{ column : "reverses_id",            key : "reversesId",            type : "id" },
		{ column : "status",                 key : "status",                type : "string" },
		{ column : "idempotency_key",        key : "idempotencyKey",        type : "string" },
		{ column : "prepared_by_user_id",    key : "preparedByUserId",      type : "id" },
		{ column : "prepared_by_name",       key : "preparedByName",        type : "string" },
		{ column : "authorised_by_user_id",  key : "authorisedByUserId",    type : "id" },
		{ column : "authorised_by_name",     key : "authorisedByName",      type : "string" }
	];

	/**
	 * The cash book: transactions of the firm, newest first. A transaction
	 * touching any ledger on a matter the viewer cannot see is left out.
	 *
	 * @filters trustAccountId, ledgerId, kind, from, to. Checked by the service.
	 */
	array function search(
		required numeric firmId,
		required numeric viewerId,
		required struct filters,
		numeric limit  = 0,
		numeric offset = 0
	){
		var where = whereFor( arguments.firmId, arguments.viewerId, arguments.filters );
		var sql   = "SELECT x.*, ( SELECT r.id FROM trust_transactions r WHERE r.reverses_id = x.id AND r.firm_id = x.firm_id ) AS reversed_by_id
		             FROM trust_transactions x " & where.sql & " ORDER BY x.transaction_date DESC, x.id DESC";

		if ( arguments.limit > 0 ) {
			sql &= " LIMIT #int( arguments.limit )# OFFSET #int( arguments.offset )#";
		}

		return shape( queryExecute( sql, where.params, { returntype : "array" } ) );
	}

	numeric function countSearch( required numeric firmId, required numeric viewerId, required struct filters ){
		var where = whereFor( arguments.firmId, arguments.viewerId, arguments.filters );

		return val( queryExecute( "SELECT COUNT(*) AS n FROM trust_transactions x " & where.sql, where.params ).n );
	}

	/** One transaction with its entries (each with its ledger and matter), or {}. Any visibility. */
	struct function findDetailed( required numeric firmId, required numeric id ){
		var rows = queryExecute(
			"SELECT x.*, ( SELECT r.id FROM trust_transactions r WHERE r.reverses_id = x.id AND r.firm_id = x.firm_id ) AS reversed_by_id
			 FROM trust_transactions x WHERE x.firm_id = :firmId AND x.id = :id",
			{ firmId : idParam( arguments.firmId ), id : idParam( arguments.id ) },
			{ returntype : "array" }
		);

		if ( rows.isEmpty() ) {
			return {};
		}

		var found = shape( rows )[ 1 ];

		found[ "entries" ] = entriesOf( arguments.firmId, found.id );

		return found;
	}

	struct function findByKey( required numeric firmId, required string idempotencyKey ){
		var row = variables.query
			.from( variables.TABLE )
			.select( [ "id" ] )
			.where( "firm_id", arguments.firmId )
			.where( "idempotency_key", arguments.idempotencyKey )
			.first();

		return row.isEmpty() ? {} : findDetailed( arguments.firmId, row.id );
	}

	array function entriesOf( required numeric firmId, required numeric transactionId ){
		var found = [];

		for ( var row in queryExecute(
			"SELECT e.id, e.ledger_id, e.amount, l.ledger_number, l.person_name, l.matter_id, m.matter_number
			 FROM trust_entries e
			 JOIN trust_ledgers l ON l.id = e.ledger_id AND l.firm_id = e.firm_id
			 JOIN matters m ON m.id = l.matter_id AND m.firm_id = l.firm_id
			 WHERE e.transaction_id = :id AND e.firm_id = :firmId
			 ORDER BY e.id",
			{ firmId : idParam( arguments.firmId ), id : idParam( arguments.transactionId ) },
			{ returntype : "array" }
		) ) {
			found.append( {
				"id"           : javacast( "long", row.id ),
				"ledgerId"     : javacast( "long", row.ledger_id ),
				"ledgerNumber" : javacast( "int", row.ledger_number ),
				"personName"   : row.person_name,
				"matterId"     : javacast( "long", row.matter_id ),
				"matterNumber" : row.matter_number,
				"amount"       : variables.money.add( row.amount, 0 )
			} );
		}

		return found;
	}

	/** The next number for this kind in this account. Call while holding the account's row lock. */
	numeric function nextNumber( required numeric firmId, required numeric accountId, required string kind ){
		return val( queryExecute(
			"SELECT COALESCE( MAX( transaction_number ), 0 ) + 1 AS n FROM trust_transactions
			 WHERE trust_account_id = :accountId AND firm_id = :firmId AND kind = :kind",
			{ firmId : idParam( arguments.firmId ), accountId : idParam( arguments.accountId ), kind : { value : arguments.kind, cfsqltype : "cf_sql_varchar" } }
		).n );
	}

	/** The cash book balance at the end of a day: every entry of the account dated on or before it. */
	string function cashBookBalance( required numeric firmId, required numeric accountId, required string asOf ){
		var found = queryExecute(
			"SELECT COALESCE( SUM( CASE x.kind WHEN 'receipt' THEN x.amount WHEN 'payment' THEN -x.amount ELSE 0 END
			                     * CASE WHEN x.reverses_id IS NULL THEN 1 ELSE -1 END ), 0 ) AS total
			 FROM trust_transactions x
			 WHERE x.trust_account_id = :accountId AND x.firm_id = :firmId AND x.transaction_date <= :asOf",
			{ firmId : idParam( arguments.firmId ), accountId : idParam( arguments.accountId ), asOf : dateParam( arguments.asOf ) }
		);

		return variables.money.add( found.total, 0 );
	}

	/** What payments and transfers relying on this authority have used, net of reversals. */
	string function usedAgainst( required numeric firmId, required numeric authorityId ){
		var found = queryExecute(
			"SELECT COALESCE( SUM( CASE WHEN x.reverses_id IS NULL THEN x.amount ELSE -x.amount END ), 0 ) AS total
			 FROM trust_transactions x WHERE x.authority_id = :authorityId AND x.firm_id = :firmId",
			{ firmId : idParam( arguments.firmId ), authorityId : idParam( arguments.authorityId ) }
		);

		return variables.money.add( found.total, 0 );
	}

	/* ----------------------------------------------------------- internals */

	private struct function whereFor( required numeric firmId, required numeric viewerId, required struct filters ){
		var walls  = variables.matters.wallFilter( arguments.viewerId );
		var sql    = "WHERE x.firm_id = :firmId
			AND NOT EXISTS ( SELECT 1 FROM trust_entries we
			                 JOIN trust_ledgers wl ON wl.id = we.ledger_id AND wl.firm_id = we.firm_id
			                 JOIN matters m ON m.id = wl.matter_id AND m.firm_id = wl.firm_id
			                 WHERE we.transaction_id = x.id AND we.firm_id = x.firm_id
			                   AND NOT ( 1 = 1 #walls.sql# ) )";
		var params = walls.params;

		params[ "firmId" ] = idParam( arguments.firmId );

		if ( structKeyExists( arguments.filters, "trustAccountId" ) ) {
			sql &= " AND x.trust_account_id = :accountId";
			params[ "accountId" ] = idParam( arguments.filters.trustAccountId );
		}

		if ( structKeyExists( arguments.filters, "ledgerId" ) ) {
			sql &= " AND EXISTS ( SELECT 1 FROM trust_entries fe WHERE fe.transaction_id = x.id AND fe.firm_id = x.firm_id AND fe.ledger_id = :ledgerId )";
			params[ "ledgerId" ] = idParam( arguments.filters.ledgerId );
		}

		if ( structKeyExists( arguments.filters, "kind" ) ) {
			sql &= " AND x.kind = :kind";
			params[ "kind" ] = { value : arguments.filters.kind, cfsqltype : "cf_sql_varchar" };
		}

		if ( structKeyExists( arguments.filters, "from" ) ) {
			sql &= " AND x.transaction_date >= :fromDate";
			params[ "fromDate" ] = dateParam( arguments.filters.from );
		}

		if ( structKeyExists( arguments.filters, "to" ) ) {
			sql &= " AND x.transaction_date <= :toDate";
			params[ "toDate" ] = dateParam( arguments.filters.to );
		}

		return { "sql" : sql, "params" : params };
	}

	private array function shape( required array rows ){
		var found = [];

		for ( var row in arguments.rows ) {
			var record = toRecord( row );

			record[ "reversedById" ] = len( textOf( row, "reversed_by_id" ) ) ? javacast( "long", row.reversed_by_id ) : "";
			record.delete( "idempotencyKey" );
			found.append( record );
		}

		return found;
	}

}
