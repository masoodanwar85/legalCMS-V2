/**
 * Disbursements, with where each stands: unbilled, reserved on a draft,
 * billed, written off, or not for billing because the trust account or the
 * client paid it. See DisbursementService.
 */
component singleton extends="billing.models.BillingRepository" {

	property name="matters" inject="MatterRepository@matters";

	variables.TABLE    = "disbursements";
	variables.ORDER_BY = [ "incurred_on" ];
	variables.FIELDS   = [
		{ column : "matter_id",          key : "matterId",        type : "id" },
		{ column : "incurred_on",        key : "incurredOn",      type : "date" },
		{ column : "description",        key : "description",     type : "string" },
		{ column : "supplier",           key : "supplier",        type : "string" },
		{ column : "amount_ex_gst",      key : "amountExGst",     type : "money" },
		{ column : "tax_code",           key : "taxCode",         type : "string" },
		{ column : "gst_amount",         key : "gstAmount",       type : "money" },
		{ column : "paid_from",          key : "paidFrom",        type : "string" },
		{ column : "status",             key : "status",          type : "string" },
		{ column : "write_off_reason",   key : "writeOffReason",  type : "string" },
		{ column : "created_by_user_id", key : "createdByUserId", type : "id" },
		{ column : "created_by_name",    key : "createdByName",   type : "string" }
	];

	variables.SELECT = "
		SELECT d.id, d.matter_id, d.incurred_on, d.description, d.supplier, d.amount_ex_gst, d.tax_code, d.gst_amount,
		       d.paid_from, d.status, d.write_off_reason, d.created_by_user_id, d.created_by_name,
		       d.version, d.created_at, d.updated_at,
		       m.matter_number, m.title AS matter_title,
		       i.id AS invoice_id, i.status AS invoice_status, i.invoice_number
		FROM disbursements d
		JOIN matters m ON m.id = d.matter_id AND m.firm_id = d.firm_id
		LEFT JOIN invoice_disbursement_allocations a ON a.disbursement_id = d.id AND a.firm_id = d.firm_id
		LEFT JOIN invoices i ON i.id = a.invoice_id AND i.firm_id = a.firm_id ";

	/** @filters matterId, state (unbilled, reserved, billed, written_off, not_billable) */
	array function search(
		required numeric firmId,
		required numeric viewerId,
		required struct filters,
		numeric limit  = 0,
		numeric offset = 0
	){
		var where = whereFor( arguments.firmId, arguments.viewerId, arguments.filters );
		var sql   = variables.SELECT & where.sql & " ORDER BY d.incurred_on DESC, d.id DESC";

		if ( arguments.limit > 0 ) {
			sql &= " LIMIT #int( arguments.limit )# OFFSET #int( arguments.offset )#";
		}

		return shape( queryExecute( sql, where.params, { returntype : "array" } ) );
	}

	numeric function countSearch( required numeric firmId, required numeric viewerId, required struct filters ){
		var where = whereFor( arguments.firmId, arguments.viewerId, arguments.filters );
		var found = queryExecute(
			"SELECT COUNT(*) AS n FROM disbursements d
			 JOIN matters m ON m.id = d.matter_id AND m.firm_id = d.firm_id
			 LEFT JOIN invoice_disbursement_allocations a ON a.disbursement_id = d.id AND a.firm_id = d.firm_id
			 LEFT JOIN invoices i ON i.id = a.invoice_id AND i.firm_id = a.firm_id " & where.sql,
			where.params
		);

		return val( found.n );
	}

	struct function findDetailed( required numeric firmId, required numeric id ){
		var rows = queryExecute(
			variables.SELECT & " WHERE d.firm_id = :firmId AND d.id = :id",
			{
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				id     : { value : arguments.id, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		);

		return rows.isEmpty() ? {} : shape( rows )[ 1 ];
	}

	/** Unbilled firm-paid disbursements of a matter: count and total including GST. */
	struct function unbilledTotals( required numeric firmId, required numeric matterId ){
		var rows = queryExecute(
			"SELECT COUNT(*) AS n, COALESCE( SUM( d.amount_ex_gst ), 0 ) AS ex_gst, COALESCE( SUM( d.gst_amount ), 0 ) AS gst
			 FROM disbursements d
			 WHERE d.firm_id = :firmId AND d.matter_id = :matterId AND d.status = 'open' AND d.paid_from = 'firm'
			   AND NOT EXISTS ( SELECT 1 FROM invoice_disbursement_allocations a WHERE a.disbursement_id = d.id AND a.firm_id = d.firm_id )",
			{
				firmId   : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				matterId : { value : arguments.matterId, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		);

		return { "count" : javacast( "int", rows[ 1 ].n ), "exGst" : toString( rows[ 1 ].ex_gst ), "gst" : toString( rows[ 1 ].gst ) };
	}

	array function unbilledIds( required numeric firmId, required numeric matterId ){
		var ids = [];

		for ( var row in queryExecute(
			"SELECT d.id FROM disbursements d
			 WHERE d.firm_id = :firmId AND d.matter_id = :matterId AND d.status = 'open' AND d.paid_from = 'firm'
			   AND NOT EXISTS ( SELECT 1 FROM invoice_disbursement_allocations a WHERE a.disbursement_id = d.id AND a.firm_id = d.firm_id )
			 ORDER BY d.incurred_on, d.id",
			{
				firmId   : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				matterId : { value : arguments.matterId, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		) ) {
			ids.append( javacast( "long", row.id ) );
		}

		return ids;
	}

	/* ----------------------------------------------------------- internals */

	private array function shape( required array rows ){
		var found = [];

		for ( var row in arguments.rows ) {
			var record = toRecord( row );

			record[ "matterNumber" ]  = row.matter_number;
			record[ "matterTitle" ]   = row.matter_title;
			record[ "invoiceId" ]     = len( textOf( row, "invoice_id" ) ) ? javacast( "long", row.invoice_id ) : "";
			record[ "invoiceNumber" ] = textOf( row, "invoice_number" );
			record[ "billingState" ]  = stateOf( record.status, record.paidFrom, textOf( row, "invoice_status" ) );
			found.append( record );
		}

		return found;
	}

	private string function stateOf( required string status, required string paidFrom, required string invoiceStatus ){
		if ( arguments.status == "written_off" ) {
			return "written_off";
		}

		if ( arguments.paidFrom != "firm" ) {
			return "not_billable";
		}

		if ( arguments.invoiceStatus == "issued" ) {
			return "billed";
		}

		return arguments.invoiceStatus == "draft" ? "reserved" : "unbilled";
	}

	private struct function whereFor( required numeric firmId, required numeric viewerId, required struct filters ){
		var walls  = variables.matters.wallFilter( arguments.viewerId );
		var sql    = "WHERE d.firm_id = :firmId " & walls.sql;
		var params = walls.params;
		var given  = arguments.filters;

		params[ "firmId" ] = { value : arguments.firmId, cfsqltype : "cf_sql_bigint" };

		if ( structKeyExists( given, "matterId" ) ) {
			sql &= " AND d.matter_id = :matterId";
			params[ "matterId" ] = { value : given.matterId, cfsqltype : "cf_sql_bigint" };
		}

		if ( structKeyExists( given, "state" ) ) {
			switch ( given.state ) {
				case "unbilled":
					sql &= " AND d.status = 'open' AND d.paid_from = 'firm' AND i.id IS NULL";
					break;
				case "reserved":
					sql &= " AND d.status = 'open' AND i.status = 'draft'";
					break;
				case "billed":
					sql &= " AND i.status = 'issued'";
					break;
				case "written_off":
					sql &= " AND d.status = 'written_off'";
					break;
				case "not_billable":
					sql &= " AND d.status = 'open' AND d.paid_from <> 'firm'";
					break;
			}
		}

		return { "sql" : sql, "params" : params };
	}

}
