/**
 * Payments received, with how much of each is not yet allocated. See
 * PaymentService.
 */
component singleton extends="billing.models.BillingRepository" {

	property name="money"   inject="Money@billing";
	property name="matters" inject="MatterRepository@matters";

	variables.TABLE    = "payments";
	variables.ORDER_BY = [ "received_on" ];
	variables.FIELDS   = [
		{ column : "received_on",         key : "receivedOn",       type : "date" },
		{ column : "amount",              key : "amount",           type : "money" },
		{ column : "method",              key : "paymentMethod",    type : "string" },
		{ column : "reference",           key : "reference",        type : "string" },
		{ column : "payer_client_id",     key : "payerClientId",    type : "id" },
		{ column : "payer_name",          key : "payerName",        type : "string" },
		{ column : "note",                key : "note",             type : "string" },
		{ column : "idempotency_key",     key : "idempotencyKey",   type : "string" },
		{ column : "status",              key : "status",           type : "string" },
		{ column : "reversed_at",         key : "reversedAt",       type : "datetime" },
		{ column : "reversal_reason",     key : "reversalReason",   type : "string" },
		{ column : "reversed_by_user_id", key : "reversedByUserId", type : "id" },
		{ column : "reversed_by_name",    key : "reversedByName",   type : "string" },
		{ column : "created_by_user_id",  key : "createdByUserId",  type : "id" },
		{ column : "created_by_name",     key : "createdByName",    type : "string" }
	];

	/** @filters status (received, reversed), unallocated (received and not fully allocated) */
	array function search(
		required numeric firmId,
		required numeric viewerId,
		required struct filters,
		numeric limit  = 0,
		numeric offset = 0
	){
		var where = whereFor( arguments.firmId, arguments.viewerId, arguments.filters );
		var sql   = "SELECT p.*, #allocated()# AS allocated FROM payments p " & where.sql & " ORDER BY p.received_on DESC, p.id DESC";

		if ( arguments.limit > 0 ) {
			sql &= " LIMIT #int( arguments.limit )# OFFSET #int( arguments.offset )#";
		}

		return shape( queryExecute( sql, where.params, { returntype : "array" } ) );
	}

	numeric function countSearch( required numeric firmId, required numeric viewerId, required struct filters ){
		var where = whereFor( arguments.firmId, arguments.viewerId, arguments.filters );

		return val( queryExecute( "SELECT COUNT(*) AS n FROM payments p " & where.sql, where.params ).n );
	}

	struct function findDetailed( required numeric firmId, required numeric id ){
		var rows = queryExecute(
			"SELECT p.*, #allocated()# AS allocated FROM payments p WHERE p.firm_id = :firmId AND p.id = :id",
			{
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				id     : { value : arguments.id, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		);

		return rows.isEmpty() ? {} : shape( rows )[ 1 ];
	}

	/** The payment recorded with this idempotency key, or {}. */
	struct function findByKey( required numeric firmId, required string idempotencyKey ){
		var row = variables.query
			.from( variables.TABLE )
			.select( [ "id" ] )
			.where( "firm_id", arguments.firmId )
			.where( "idempotency_key", arguments.idempotencyKey )
			.first();

		return row.isEmpty() ? {} : findDetailed( arguments.firmId, row.id );
	}

	/* ----------------------------------------------------------- internals */

	private string function allocated(){
		return "( SELECT COALESCE( SUM( pa.amount ), 0 ) FROM payment_allocations pa WHERE pa.payment_id = p.id AND pa.firm_id = p.firm_id )";
	}

	private array function shape( required array rows ){
		var found = [];

		for ( var row in arguments.rows ) {
			var record = toRecord( row );

			record[ "allocated" ]   = variables.money.add( row.allocated, 0 );
			record[ "unallocated" ] = record.status == "received" ? variables.money.subtract( record.amount, record.allocated ) : "0.00";
			found.append( record );
		}

		return found;
	}

	/**
	 * Leaves out a payment with any allocation to an invoice on a matter the
	 * viewer cannot see: `NOT ( 1 = 1 AND <wall> )` is "behind a wall".
	 */
	private struct function whereFor( required numeric firmId, required numeric viewerId, required struct filters ){
		var walls  = variables.matters.wallFilter( arguments.viewerId );
		var sql    = "WHERE p.firm_id = :firmId
			AND NOT EXISTS ( SELECT 1 FROM payment_allocations wpa
			                 JOIN invoices wi ON wi.id = wpa.invoice_id AND wi.firm_id = wpa.firm_id
			                 JOIN matters m ON m.id = wi.matter_id AND m.firm_id = wi.firm_id
			                 WHERE wpa.payment_id = p.id AND wpa.firm_id = p.firm_id
			                   AND NOT ( 1 = 1 #walls.sql# ) )";
		var params = walls.params;

		params[ "firmId" ] = { value : arguments.firmId, cfsqltype : "cf_sql_bigint" };

		if ( structKeyExists( arguments.filters, "status" ) ) {
			sql &= " AND p.status = :paymentStatus";
			params[ "paymentStatus" ] = { value : arguments.filters.status, cfsqltype : "cf_sql_varchar" };
		}

		if ( structKeyExists( arguments.filters, "unallocated" ) ) {
			sql &= " AND p.status = 'received' AND p.amount > #allocated()#";
		}

		return { "sql" : sql, "params" : params };
	}

}
