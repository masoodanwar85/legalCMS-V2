/** Fee earners' hourly rates, each from a date. Never edited. See CostsService. */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "staff_billing_rates";
	variables.ORDER_BY = [ "staff_id" ];
	variables.FIELDS   = [
		{ column : "staff_id",           key : "staffId",         type : "id" },
		{ column : "effective_from",     key : "effectiveFrom",   type : "date" },
		{ column : "hourly_rate",        key : "hourlyRate",      type : "money" },
		{ column : "note",               key : "note",            type : "string" },
		{ column : "created_by_user_id", key : "createdByUserId", type : "id" },
		{ column : "created_by_name",    key : "createdByName",   type : "string" }
	];

	/** Rates newest first, with the fee earner's name; one fee earner's when staffId > 0. */
	array function listWithNames( required numeric firmId, numeric staffId = 0 ){
		var sql    = "
			SELECT r.id, r.staff_id, r.effective_from, r.hourly_rate, r.note, r.created_by_user_id, r.created_by_name,
			       r.version, r.created_at, r.updated_at,
			       s.first_name, s.last_name, s.initials
			FROM staff_billing_rates r
			JOIN staff s ON s.id = r.staff_id AND s.firm_id = r.firm_id
			WHERE r.firm_id = :firmId";
		var params = { firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" } };

		if ( arguments.staffId > 0 ) {
			sql &= " AND r.staff_id = :staffId";
			params[ "staffId" ] = { value : arguments.staffId, cfsqltype : "cf_sql_bigint" };
		}

		var found = [];

		for ( var row in queryExecute( sql & " ORDER BY s.last_name, s.first_name, r.effective_from DESC", params, { returntype : "array" } ) ) {
			var record = toRecord( row );

			record[ "staffName" ] = row.first_name & " " & row.last_name;
			found.append( record );
		}

		return found;
	}

}
