/**
 * Time entries, with where each stands: unbilled, on a draft invoice
 * (reserved), billed on an issued one, or written off. See TimeService.
 */
component singleton extends="billing.models.BillingRepository" {

	property name="matters" inject="MatterRepository@matters";
	property name="money"   inject="Money@billing";

	variables.TABLE    = "time_entries";
	variables.ORDER_BY = [ "work_date" ];
	variables.FIELDS   = [
		{ column : "matter_id",             key : "matterId",           type : "id" },
		{ column : "staff_id",              key : "staffId",            type : "id" },
		{ column : "work_date",             key : "workDate",           type : "date" },
		{ column : "duration_minutes",      key : "durationMinutes",    type : "int" },
		{ column : "actual_seconds",        key : "actualSeconds",      type : "int" },
		{ column : "chargeable_minutes",    key : "chargeableMinutes",  type : "int" },
		{ column : "billing_unit_minutes",  key : "billingUnitMinutes", type : "int" },
		{ column : "description",           key : "description",        type : "string" },
		{ column : "charge_basis",          key : "chargeBasis",        type : "string" },
		{ column : "hourly_rate",           key : "hourlyRate",         type : "money" },
		{ column : "amount",                key : "amount",             type : "money" },
		{ column : "charging_rule_id",      key : "chargingRuleId",     type : "id" },
		{ column : "staff_billing_rate_id", key : "staffBillingRateId", type : "id" },
		{ column : "status",                key : "status",             type : "string" },
		{ column : "write_off_reason",      key : "writeOffReason",     type : "string" },
		{ column : "created_by_user_id",    key : "createdByUserId",    type : "id" },
		{ column : "created_by_name",       key : "createdByName",      type : "string" }
	];

	variables.SELECT = "
		SELECT t.id, t.matter_id, t.staff_id, t.work_date, t.duration_minutes, t.actual_seconds, t.chargeable_minutes,
		       t.billing_unit_minutes, t.description, t.charge_basis, t.hourly_rate, t.amount, t.charging_rule_id,
		       t.staff_billing_rate_id, t.status, t.write_off_reason, t.created_by_user_id, t.created_by_name,
		       t.version, t.created_at, t.updated_at,
		       m.matter_number, m.title AS matter_title,
		       s.first_name, s.last_name, s.initials,
		       ( SELECT COALESCE( SUM( x.amount_change ), 0 ) FROM time_adjustments x
		         WHERE x.time_entry_id = t.id AND x.firm_id = t.firm_id ) AS adjustment_total,
		       i.id AS invoice_id, i.status AS invoice_status, i.invoice_number
		FROM time_entries t
		JOIN matters m ON m.id = t.matter_id AND m.firm_id = t.firm_id
		JOIN staff s ON s.id = t.staff_id AND s.firm_id = t.firm_id
		LEFT JOIN invoice_time_allocations a ON a.time_entry_id = t.id AND a.firm_id = t.firm_id
		LEFT JOIN invoices i ON i.id = a.invoice_id AND i.firm_id = a.firm_id ";

	/**
	 * @filters matterId, staffId, state (unbilled, reserved, billed,
	 *          written_off), from, to. Values already checked by the service.
	 */
	array function search(
		required numeric firmId,
		required numeric viewerId,
		required struct filters,
		numeric limit  = 0,
		numeric offset = 0
	){
		var where = whereFor( arguments.firmId, arguments.viewerId, arguments.filters );
		var sql   = variables.SELECT & where.sql & " ORDER BY t.work_date DESC, t.id DESC";

		if ( arguments.limit > 0 ) {
			sql &= " LIMIT #int( arguments.limit )# OFFSET #int( arguments.offset )#";
		}

		return shape( queryExecute( sql, where.params, { returntype : "array" } ) );
	}

	numeric function countSearch( required numeric firmId, required numeric viewerId, required struct filters ){
		var where = whereFor( arguments.firmId, arguments.viewerId, arguments.filters );
		var found = queryExecute(
			"SELECT COUNT(*) AS n FROM time_entries t
			 JOIN matters m ON m.id = t.matter_id AND m.firm_id = t.firm_id
			 LEFT JOIN invoice_time_allocations a ON a.time_entry_id = t.id AND a.firm_id = t.firm_id
			 LEFT JOIN invoices i ON i.id = a.invoice_id AND i.firm_id = a.firm_id " & where.sql,
			where.params
		);

		return val( found.n );
	}

	/** One entry with its state, or {} (any visibility: the service checks the walls). */
	struct function findDetailed( required numeric firmId, required numeric id ){
		var rows = queryExecute(
			variables.SELECT & " WHERE t.firm_id = :firmId AND t.id = :id",
			{
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				id     : { value : arguments.id, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		);

		return rows.isEmpty() ? {} : shape( rows )[ 1 ];
	}

	/** Sums for a matter: unbilled time value (after adjustments) and its count. */
	struct function unbilledTotals( required numeric firmId, required numeric matterId ){
		var rows = queryExecute(
			"SELECT COUNT(*) AS n,
			        COALESCE( SUM( t.amount + ( SELECT COALESCE( SUM( x.amount_change ), 0 ) FROM time_adjustments x
			                                    WHERE x.time_entry_id = t.id AND x.firm_id = t.firm_id ) ), 0 ) AS total
			 FROM time_entries t
			 WHERE t.firm_id = :firmId AND t.matter_id = :matterId AND t.status = 'open' AND t.charge_basis = 'hourly'
			   AND NOT EXISTS ( SELECT 1 FROM invoice_time_allocations a WHERE a.time_entry_id = t.id AND a.firm_id = t.firm_id )",
			{
				firmId   : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				matterId : { value : arguments.matterId, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		);

		return { "count" : javacast( "int", rows[ 1 ].n ), "total" : toString( rows[ 1 ].total ) };
	}

	/** The ids of a matter's unbilled hourly entries, oldest first. */
	array function unbilledIds( required numeric firmId, required numeric matterId ){
		var ids = [];

		for ( var row in queryExecute(
			"SELECT t.id FROM time_entries t
			 WHERE t.firm_id = :firmId AND t.matter_id = :matterId AND t.status = 'open' AND t.charge_basis = 'hourly'
			   AND NOT EXISTS ( SELECT 1 FROM invoice_time_allocations a WHERE a.time_entry_id = t.id AND a.firm_id = t.firm_id )
			 ORDER BY t.work_date, t.id",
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
			var record   = toRecord( row );
			var invoiceStatus = textOf( row, "invoice_status" );

			record[ "matterNumber" ]     = row.matter_number;
			record[ "matterTitle" ]      = row.matter_title;
			record[ "staffName" ]        = row.first_name & " " & row.last_name;
			record[ "staffInitials" ]    = textOf( row, "initials" );
			record[ "adjustmentTotal" ]  = variables.money.add( row.adjustment_total, 0 );
			record[ "billableAmount" ]   = variables.money.add( row.amount, row.adjustment_total );
			record[ "invoiceId" ]        = len( textOf( row, "invoice_id" ) ) ? javacast( "long", row.invoice_id ) : "";
			record[ "invoiceNumber" ]    = textOf( row, "invoice_number" );
			record[ "billingState" ]     = stateOf( record.status, invoiceStatus );
			found.append( record );
		}

		return found;
	}

	private string function stateOf( required string status, required string invoiceStatus ){
		if ( arguments.status == "written_off" ) {
			return "written_off";
		}

		if ( arguments.invoiceStatus == "issued" ) {
			return "billed";
		}

		return arguments.invoiceStatus == "draft" ? "reserved" : "unbilled";
	}

	private struct function whereFor( required numeric firmId, required numeric viewerId, required struct filters ){
		var walls  = variables.matters.wallFilter( arguments.viewerId );
		var sql    = "WHERE t.firm_id = :firmId " & walls.sql;
		var params = walls.params;
		var given  = arguments.filters;

		params[ "firmId" ] = { value : arguments.firmId, cfsqltype : "cf_sql_bigint" };

		if ( structKeyExists( given, "matterId" ) ) {
			sql &= " AND t.matter_id = :matterId";
			params[ "matterId" ] = { value : given.matterId, cfsqltype : "cf_sql_bigint" };
		}

		if ( structKeyExists( given, "staffId" ) ) {
			sql &= " AND t.staff_id = :staffId";
			params[ "staffId" ] = { value : given.staffId, cfsqltype : "cf_sql_bigint" };
		}

		if ( structKeyExists( given, "from" ) ) {
			sql &= " AND t.work_date >= :fromDay";
			params[ "fromDay" ] = { value : given.from, cfsqltype : "cf_sql_date" };
		}

		if ( structKeyExists( given, "to" ) ) {
			sql &= " AND t.work_date <= :toDay";
			params[ "toDay" ] = { value : given.to, cfsqltype : "cf_sql_date" };
		}

		if ( structKeyExists( given, "state" ) ) {
			switch ( given.state ) {
				case "unbilled":
					sql &= " AND t.status = 'open' AND i.id IS NULL";
					break;
				case "reserved":
					sql &= " AND t.status = 'open' AND i.status = 'draft'";
					break;
				case "billed":
					sql &= " AND i.status = 'issued'";
					break;
				case "written_off":
					sql &= " AND t.status = 'written_off'";
					break;
			}
		}

		return { "sql" : sql, "params" : params };
	}

}
