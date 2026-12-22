/**
 * Invoices, with what each still owes. Nothing owed is stored: it is the
 * total less payments allocated (from payments not reversed) and credit
 * notes, worked out on every read. See InvoiceService.
 */
component singleton extends="billing.models.BillingRepository" {

	property name="matters" inject="MatterRepository@matters";
	property name="money"   inject="Money@billing";

	variables.TABLE    = "invoices";
	variables.ORDER_BY = [ "created_at" ];
	variables.FIELDS   = [
		{ column : "matter_id",          key : "matterId",        type : "id" },
		{ column : "invoice_number",     key : "invoiceNumber",   type : "string" },
		{ column : "status",             key : "status",          type : "string" },
		{ column : "bill_to_client_id",  key : "billToClientId",  type : "id" },
		{ column : "bill_to_name",       key : "billToName",      type : "string" },
		{ column : "gst_rate",           key : "gstRate",         type : "money" },
		{ column : "issued_on",          key : "issuedOn",        type : "date" },
		{ column : "due_on",             key : "dueOn",           type : "date" },
		{ column : "subtotal_ex_gst",    key : "subtotalExGst",   type : "money" },
		{ column : "gst_total",          key : "gstTotal",        type : "money" },
		{ column : "total",              key : "total",           type : "money" },
		{ column : "notes",              key : "notes",           type : "string" },
		{ column : "issue_key",          key : "issueKey",        type : "string" },
		{ column : "issued_by_user_id",  key : "issuedByUserId",  type : "id" },
		{ column : "issued_by_name",     key : "issuedByName",    type : "string" },
		{ column : "created_by_user_id", key : "createdByUserId", type : "id" },
		{ column : "created_by_name",    key : "createdByName",   type : "string" }
	];

	variables.PAID = "( SELECT COALESCE( SUM( pa.amount ), 0 ) FROM payment_allocations pa
	                    JOIN payments p ON p.id = pa.payment_id AND p.firm_id = pa.firm_id
	                    WHERE pa.invoice_id = i.id AND pa.firm_id = i.firm_id AND p.status = 'received' )";
	variables.CREDITED = "( SELECT COALESCE( SUM( cn.total ), 0 ) FROM credit_notes cn
	                        WHERE cn.invoice_id = i.id AND cn.firm_id = i.firm_id )";
	variables.LINES_EX  = "( SELECT COALESCE( SUM( l.amount_ex_gst ), 0 ) FROM invoice_lines l WHERE l.invoice_id = i.id AND l.firm_id = i.firm_id )";
	variables.LINES_GST = "( SELECT COALESCE( SUM( l.gst_amount ), 0 ) FROM invoice_lines l WHERE l.invoice_id = i.id AND l.firm_id = i.firm_id )";

	variables.SELECT = "
		SELECT i.id, i.matter_id, i.invoice_number, i.status, i.bill_to_client_id, i.bill_to_name, i.gst_rate,
		       i.issued_on, i.due_on, i.subtotal_ex_gst, i.gst_total, i.total, i.notes, i.issue_key,
		       i.issued_by_user_id, i.issued_by_name, i.created_by_user_id, i.created_by_name,
		       i.version, i.created_at, i.updated_at,
		       m.matter_number, m.title AS matter_title,
		       #variables.PAID# AS paid, #variables.CREDITED# AS credited,
		       #variables.LINES_EX# AS lines_ex_gst, #variables.LINES_GST# AS lines_gst
		FROM invoices i
		JOIN matters m ON m.id = i.matter_id AND m.firm_id = i.firm_id ";

	/** @filters matterId, status (draft, issued), unpaid (issued and still owing) */
	array function search(
		required numeric firmId,
		required numeric viewerId,
		required struct filters,
		numeric limit  = 0,
		numeric offset = 0
	){
		var where = whereFor( arguments.firmId, arguments.viewerId, arguments.filters );
		var sql   = variables.SELECT & where.sql & " ORDER BY i.status, i.issued_on DESC, i.id DESC";

		if ( arguments.limit > 0 ) {
			sql &= " LIMIT #int( arguments.limit )# OFFSET #int( arguments.offset )#";
		}

		return shape( queryExecute( sql, where.params, { returntype : "array" } ) );
	}

	numeric function countSearch( required numeric firmId, required numeric viewerId, required struct filters ){
		var where = whereFor( arguments.firmId, arguments.viewerId, arguments.filters );
		var found = queryExecute(
			"SELECT COUNT(*) AS n FROM invoices i JOIN matters m ON m.id = i.matter_id AND m.firm_id = i.firm_id " & where.sql,
			where.params
		);

		return val( found.n );
	}

	/** One invoice with its balances, or {} (any visibility: the service checks the walls). */
	struct function findDetailed( required numeric firmId, required numeric id ){
		var rows = queryExecute(
			variables.SELECT & " WHERE i.firm_id = :firmId AND i.id = :id",
			{
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				id     : { value : arguments.id, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		);

		return rows.isEmpty() ? {} : shape( rows )[ 1 ];
	}

	/** The invoices the `unpaid` filter lists, added up. Overdue: due before `today`. */
	struct function unpaidTotals( required numeric firmId, required numeric viewerId, required string today ){
		var where = whereFor( arguments.firmId, arguments.viewerId, { "unpaid" : true } );

		where.params[ "today" ] = { value : arguments.today, cfsqltype : "cf_sql_date" };

		var row = queryExecute(
			"SELECT COUNT(*) AS n, COALESCE( SUM( owing ), 0 ) AS outstanding,
			        COALESCE( SUM( CASE WHEN due_on < :today THEN 1 ELSE 0 END ), 0 ) AS overdue_count,
			        COALESCE( SUM( CASE WHEN due_on < :today THEN owing ELSE 0 END ), 0 ) AS overdue
			 FROM ( SELECT i.due_on, i.total - #variables.PAID# - #variables.CREDITED# AS owing
			        FROM invoices i JOIN matters m ON m.id = i.matter_id AND m.firm_id = i.firm_id #where.sql# ) unpaid",
			where.params,
			{ returntype : "array" }
		)[ 1 ];

		return {
			"count"        : javacast( "int", row.n ),
			"outstanding"  : variables.money.add( row.outstanding, 0 ),
			"overdueCount" : javacast( "int", row.overdue_count ),
			"overdue"      : variables.money.add( row.overdue, 0 )
		};
	}

	/** A matter's totals: issued, credited, paid. */
	struct function matterTotals( required numeric firmId, required numeric matterId ){
		var rows = queryExecute(
			"SELECT COALESCE( SUM( i.total ), 0 ) AS billed, COALESCE( SUM( i.subtotal_ex_gst ), 0 ) AS billed_ex_gst,
			        COALESCE( SUM( #variables.CREDITED# ), 0 ) AS credited,
			        COALESCE( SUM( #variables.PAID# ), 0 ) AS paid
			 FROM invoices i
			 WHERE i.firm_id = :firmId AND i.matter_id = :matterId AND i.status = 'issued'",
			{
				firmId   : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				matterId : { value : arguments.matterId, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		);

		return {
			"billed"      : variables.money.add( rows[ 1 ].billed, 0 ),
			"billedExGst" : variables.money.add( rows[ 1 ].billed_ex_gst, 0 ),
			"credited"    : variables.money.add( rows[ 1 ].credited, 0 ),
			"paid"        : variables.money.add( rows[ 1 ].paid, 0 )
		};
	}

	/* ----------------------------------------------------------- internals */

	private array function shape( required array rows ){
		var found = [];

		for ( var row in arguments.rows ) {
			var record = toRecord( row );
			var issued = record.status == "issued";

			record[ "matterNumber" ] = row.matter_number;
			record[ "matterTitle" ]  = row.matter_title;

			// A draft shows what it would come to; an issued invoice shows what it was issued at.
			if ( !issued ) {
				record[ "subtotalExGst" ] = variables.money.add( row.lines_ex_gst, 0 );
				record[ "gstTotal" ]      = variables.money.add( row.lines_gst, 0 );
				record[ "total" ]         = variables.money.add( row.lines_ex_gst, row.lines_gst );
			}

			record[ "paid" ]        = variables.money.add( row.paid, 0 );
			record[ "credited" ]    = variables.money.add( row.credited, 0 );
			record[ "outstanding" ] = issued
				? variables.money.subtract( variables.money.subtract( record.total, record.paid ), record.credited )
				: "0.00";
			found.append( record );
		}

		return found;
	}

	private struct function whereFor( required numeric firmId, required numeric viewerId, required struct filters ){
		var walls  = variables.matters.wallFilter( arguments.viewerId );
		var sql    = "WHERE i.firm_id = :firmId " & walls.sql;
		var params = walls.params;
		var given  = arguments.filters;

		params[ "firmId" ] = { value : arguments.firmId, cfsqltype : "cf_sql_bigint" };

		if ( structKeyExists( given, "matterId" ) ) {
			sql &= " AND i.matter_id = :matterId";
			params[ "matterId" ] = { value : given.matterId, cfsqltype : "cf_sql_bigint" };
		}

		if ( structKeyExists( given, "status" ) ) {
			sql &= " AND i.status = :invoiceStatus";
			params[ "invoiceStatus" ] = { value : given.status, cfsqltype : "cf_sql_varchar" };
		}

		if ( structKeyExists( given, "unpaid" ) ) {
			sql &= " AND i.status = 'issued' AND i.total - #variables.PAID# - #variables.CREDITED# > 0";
		}

		return { "sql" : sql, "params" : params };
	}

}
