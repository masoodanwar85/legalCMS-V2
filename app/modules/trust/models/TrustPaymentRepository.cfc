/** Payments prepared for someone else to authorise. See TrustPaymentService. */
component singleton extends="trust.models.TrustRepository" {

	property name="matters" inject="MatterRepository@matters";

	variables.TABLE    = "trust_payment_requests";
	variables.ORDER_BY = [ "created_at" ];
	// Keyed as the payment's input is, so a stored request is checked again as it was typed.
	variables.FIELDS   = [
		{ column : "ledger_id",           key : "ledgerId",         type : "id" },
		{ column : "authority_id",        key : "authorityId",      type : "id" },
		{ column : "invoice_id",          key : "invoiceId",        type : "id" },
		{ column : "amount",              key : "amount",           type : "money" },
		{ column : "paid_on",             key : "paidOn",           type : "date" },
		{ column : "payment_form",        key : "paymentForm",      type : "string" },
		{ column : "payee_name",          key : "payeeName",        type : "string" },
		{ column : "reference",           key : "reference",        type : "string" },
		{ column : "purpose",             key : "purpose",          type : "string" },
		{ column : "status",              key : "status",           type : "string" },
		{ column : "idempotency_key",     key : "idempotencyKey",   type : "string" },
		{ column : "prepared_by_user_id", key : "preparedByUserId", type : "id" },
		{ column : "prepared_by_name",    key : "preparedByName",   type : "string" },
		{ column : "decided_at",          key : "decidedAt",        type : "datetime" },
		{ column : "decided_by_user_id",  key : "decidedByUserId",  type : "id" },
		{ column : "decided_by_name",     key : "decidedByName",    type : "string" },
		{ column : "rejected_reason",     key : "rejectedReason",   type : "string" },
		{ column : "transaction_id",      key : "transactionId",    type : "id" }
	];

	variables.SELECT = "
		SELECT r.*, l.ledger_number, l.person_name, l.matter_id, l.trust_account_id, m.matter_number
		FROM trust_payment_requests r
		JOIN trust_ledgers l ON l.id = r.ledger_id AND l.firm_id = r.firm_id
		JOIN matters m ON m.id = l.matter_id AND m.firm_id = l.firm_id ";

	/** Requests the viewer may see, newest first. @filters status, ledgerId. Checked by the service. */
	array function search(
		required numeric firmId,
		required numeric viewerId,
		required struct filters,
		numeric limit  = 0,
		numeric offset = 0
	){
		var where = whereFor( arguments.firmId, arguments.viewerId, arguments.filters );
		var sql   = variables.SELECT & where.sql & " ORDER BY r.id DESC";

		if ( arguments.limit > 0 ) {
			sql &= " LIMIT #int( arguments.limit )# OFFSET #int( arguments.offset )#";
		}

		return shape( queryExecute( sql, where.params, { returntype : "array" } ) );
	}

	numeric function countSearch( required numeric firmId, required numeric viewerId, required struct filters ){
		var where = whereFor( arguments.firmId, arguments.viewerId, arguments.filters );

		return val( queryExecute( "SELECT COUNT(*) AS n FROM ( " & variables.SELECT & where.sql & " ) found", where.params ).n );
	}

	/** One request with its ledger and matter, or {} (any visibility: the service checks the walls). */
	struct function findDetailed( required numeric firmId, required numeric id ){
		var rows = queryExecute(
			variables.SELECT & " WHERE r.firm_id = :firmId AND r.id = :id",
			{ firmId : idParam( arguments.firmId ), id : idParam( arguments.id ) },
			{ returntype : "array" }
		);

		return rows.isEmpty() ? {} : shape( rows )[ 1 ];
	}

	struct function findByKey( required numeric firmId, required string idempotencyKey ){
		var row = variables.query
			.from( variables.TABLE )
			.select( selectColumns() )
			.where( "firm_id", arguments.firmId )
			.where( "idempotency_key", arguments.idempotencyKey )
			.first();

		return row.isEmpty() ? {} : toRecord( row );
	}

	private struct function whereFor( required numeric firmId, required numeric viewerId, required struct filters ){
		var walls  = variables.matters.wallFilter( arguments.viewerId );
		var sql    = "WHERE r.firm_id = :firmId " & walls.sql;
		var params = walls.params;

		params[ "firmId" ] = idParam( arguments.firmId );

		if ( structKeyExists( arguments.filters, "status" ) ) {
			sql &= " AND r.status = :requestStatus";
			params[ "requestStatus" ] = { value : arguments.filters.status, cfsqltype : "cf_sql_varchar" };
		}

		if ( structKeyExists( arguments.filters, "ledgerId" ) ) {
			sql &= " AND r.ledger_id = :ledgerId";
			params[ "ledgerId" ] = idParam( arguments.filters.ledgerId );
		}

		return { "sql" : sql, "params" : params };
	}

	private array function shape( required array rows ){
		var found = [];

		for ( var row in arguments.rows ) {
			var record = toRecord( row );

			record[ "ledgerNumber" ]   = javacast( "int", row.ledger_number );
			record[ "personName" ]     = row.person_name;
			record[ "matterId" ]       = javacast( "long", row.matter_id );
			record[ "matterNumber" ]   = row.matter_number;
			record[ "trustAccountId" ] = javacast( "long", row.trust_account_id );
			record.delete( "idempotencyKey" );
			found.append( record );
		}

		return found;
	}

}
