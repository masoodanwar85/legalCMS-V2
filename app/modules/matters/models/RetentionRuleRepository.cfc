/** How long the firm keeps closed files, and which files that leaves where. See RetentionService. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	property name="matters" inject="MatterRepository@matters";

	variables.TABLE    = "retention_rules";
	variables.ORDER_BY = [ "matter_type_id" ];
	variables.FIELDS   = [
		{ column : "matter_type_id", key : "matterTypeId", type : "id" },
		{ column : "years",          key : "years",        type : "int" },
		{ column : "source",         key : "source",       type : "string" }
	];

	/**
	 * Matters with where they stand, for a viewer (the walls apply). Worked
	 * out in one place so a matter's page and the list cannot disagree.
	 *
	 * @today   `yyyy-mm-dd` where the firm works
	 * @filters matterId (0 for any) and state ("" for any that is closed or held)
	 */
	array function records(
		required numeric firmId,
		required numeric viewerId,
		required string today,
		required struct filters,
		numeric limit  = 25,
		numeric offset = 0
	){
		var built  = recordsSql( argumentCollection = arguments );
		var params = built.params;
		var found  = [];

		params[ "pageLimit" ]  = { value : arguments.limit, cfsqltype : "cf_sql_integer" };
		params[ "pageOffset" ] = { value : arguments.offset, cfsqltype : "cf_sql_integer" };

		for ( var row in queryExecute(
			built.sql & " ORDER BY keep_until IS NULL, keep_until, id LIMIT :pageLimit OFFSET :pageOffset",
			params,
			{ returntype : "array" }
		) ) {
			found.append( {
				"matterId"     : javacast( "long", row.id ),
				"matterNumber" : row.matter_number,
				"title"        : row.title,
				"typeName"     : row.type_name ?: "",
				"closedOn"     : dayOf( row.closed_on ?: "" ),
				"state"        : row.state,
				"years"        : len( row.years ?: "" ) ? javacast( "int", row.years ) : "",
				"keepUntil"    : dayOf( row.keep_until ?: "" ),
				"source"       : row.source ?: ""
			} );
		}

		return found;
	}

	numeric function countRecords( required numeric firmId, required numeric viewerId, required string today, required struct filters ){
		var built = recordsSql( argumentCollection = arguments );

		return val( queryExecute( "SELECT COUNT(*) AS n FROM ( " & built.sql & " ) counted", built.params, { returntype : "array" } )[ 1 ].n );
	}

	/**
	 * The rule of the matter's own type, else the one for every other matter.
	 * A hold comes before any period. A closed matter with no closing date
	 * reads as having no period, never as past it.
	 */
	private struct function recordsSql( required numeric firmId, required numeric viewerId, required string today, required struct filters ){
		var wall   = variables.matters.wallFilter( arguments.viewerId );
		var params = wall.params;
		var sql    = "
			SELECT * FROM (
				SELECT r.*, CASE
					WHEN r.held = 1 THEN 'held'
					WHEN r.status <> 'closed' THEN 'open'
					WHEN r.rule_id IS NULL OR r.closed_on IS NULL THEN 'no_period'
					WHEN r.years IS NULL THEN 'permanent'
					WHEN r.keep_until < :today THEN 'ended'
					ELSE 'keeping' END AS state
				FROM (
					SELECT m.id, m.matter_number, m.title, m.status, m.closed_on, t.name AS type_name,
					       rr.id AS rule_id, rr.years, rr.source,
					       DATE_ADD( m.closed_on, INTERVAL rr.years YEAR ) AS keep_until,
					       EXISTS ( SELECT 1 FROM legal_holds h
					                WHERE h.matter_id = m.id AND h.firm_id = m.firm_id AND h.released_at IS NULL ) AS held
					FROM matters m
					LEFT JOIN matter_types t ON t.id = m.matter_type_id AND t.firm_id = m.firm_id
					LEFT JOIN retention_rules rr ON rr.firm_id = m.firm_id AND rr.id = COALESCE(
						( SELECT own.id FROM retention_rules own WHERE own.firm_id = m.firm_id AND own.matter_type_id = m.matter_type_id ),
						( SELECT rest.id FROM retention_rules rest WHERE rest.firm_id = m.firm_id AND rest.matter_type_id IS NULL )
					)
					WHERE m.firm_id = :firmId " & wall.sql & ( arguments.filters.matterId > 0 ? " AND m.id = :matterId" : "" ) & "
				) r
			) records
			WHERE 1 = 1";

		params[ "firmId" ] = { value : arguments.firmId, cfsqltype : "cf_sql_bigint" };
		params[ "today" ]  = { value : arguments.today, cfsqltype : "cf_sql_date" };

		if ( arguments.filters.matterId > 0 ) {
			params[ "matterId" ] = { value : arguments.filters.matterId, cfsqltype : "cf_sql_bigint" };
		} else if ( len( arguments.filters.state ) ) {
			sql &= " AND state = :state";
			params[ "state" ] = { value : arguments.filters.state, cfsqltype : "cf_sql_varchar" };
		} else {
			sql &= " AND state <> 'open'";
		}

		return { "sql" : sql, "params" : params };
	}

	private string function dayOf( required any raw ){
		return len( arguments.raw ) ? dateFormat( arguments.raw, "yyyy-mm-dd" ) : "";
	}

}
