/** The safe custody register. See CustodyService. */
component singleton extends="billing.models.BillingRepository" {

	property name="matters" inject="MatterRepository@matters";

	variables.TABLE    = "custody_records";
	variables.ORDER_BY = [ "received_on" ];
	variables.FIELDS   = [
		{ column : "matter_id",          key : "matterId",         type : "id" },
		{ column : "will_id",            key : "willId",           type : "id" },
		{ column : "kind",               key : "kind",             type : "string" },
		{ column : "description",        key : "description",      type : "string" },
		{ column : "owner_name",         key : "ownerName",        type : "string" },
		{ column : "packet_reference",   key : "packetReference",  type : "string" },
		{ column : "location",           key : "location",         type : "string" },
		{ column : "received_on",        key : "receivedOn",       type : "date" },
		{ column : "received_from",      key : "receivedFrom",     type : "string" },
		{ column : "status",             key : "status",           type : "string" },
		{ column : "released_on",        key : "releasedOn",       type : "date" },
		{ column : "released_to",        key : "releasedTo",       type : "string" },
		{ column : "release_authority",  key : "releaseAuthority", type : "string" },
		{ column : "released_by_name",   key : "releasedByName",   type : "string" },
		{ column : "created_by_user_id", key : "createdByUserId",  type : "id" },
		{ column : "created_by_name",    key : "createdByName",    type : "string" }
	];

	/**
	 * Newest first, only on matters the viewer may see, each with its matter's number and title.
	 *
	 * @filters q, status, matterId. Checked by the service.
	 */
	array function search(
		required numeric firmId,
		required numeric viewerId,
		required struct filters,
		numeric limit  = 25,
		numeric offset = 0
	){
		var built = searchSql( arguments.firmId, arguments.viewerId, arguments.filters );
		var found = [];

		for ( var row in queryExecute(
			"SELECT x.*, m.matter_number, m.title AS matter_title " & built.sql
			& " ORDER BY x.created_at DESC, x.id DESC LIMIT #int( arguments.limit )# OFFSET #int( arguments.offset )#",
			built.params,
			{ returntype : "array" }
		) ) {
			var record = toRecord( row );

			record[ "matterNumber" ] = row.matter_number;
			record[ "matterTitle" ]  = row.matter_title;
			found.append( record );
		}

		return found;
	}

	numeric function countSearch( required numeric firmId, required numeric viewerId, required struct filters ){
		var built = searchSql( arguments.firmId, arguments.viewerId, arguments.filters );

		return val( queryExecute( "SELECT COUNT(*) AS n " & built.sql, built.params ).n );
	}

	private struct function searchSql( required numeric firmId, required numeric viewerId, required struct filters ){
		var walls  = variables.matters.wallFilter( arguments.viewerId );
		var params = walls.params;
		var sql    = "FROM `#variables.TABLE#` x
			JOIN matters m ON m.id = x.matter_id AND m.firm_id = x.firm_id
			WHERE x.firm_id = :firmId " & walls.sql;

		params[ "firmId" ] = { value : arguments.firmId, cfsqltype : "cf_sql_bigint" };

		if ( arguments.filters.matterId > 0 ) {
			sql &= " AND x.matter_id = :matterId";
			params[ "matterId" ] = { value : arguments.filters.matterId, cfsqltype : "cf_sql_bigint" };
		}

		if ( len( arguments.filters.status ) ) {
			sql &= " AND x.status = :status";
			params[ "status" ] = { value : arguments.filters.status, cfsqltype : "cf_sql_varchar" };
		}

		if ( len( arguments.filters.q ) ) {
			sql &= " AND ( INSTR( x.owner_name, :q ) > 0 OR INSTR( x.description, :q ) > 0 OR INSTR( x.packet_reference, :q ) > 0 OR INSTR( x.location, :q ) > 0 OR INSTR( m.matter_number, :q ) > 0 )";
			params[ "q" ] = { value : arguments.filters.q, cfsqltype : "cf_sql_varchar" };
		}

		return { "sql" : sql, "params" : params };
	}

}
