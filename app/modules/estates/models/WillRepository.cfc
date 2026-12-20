/** Wills and codicils. See WillService. */
component singleton extends="billing.models.BillingRepository" {

	property name="matters" inject="MatterRepository@matters";

	variables.TABLE    = "wills";
	variables.ORDER_BY = [ "created_at" ];
	variables.FIELDS   = [
		{ column : "matter_id",           key : "matterId",         type : "id" },
		{ column : "client_id",           key : "clientId",         type : "id" },
		{ column : "testator_name",       key : "testatorName",     type : "string" },
		{ column : "kind",                key : "kind",             type : "string" },
		{ column : "background",          key : "background",       type : "string" },
		{ column : "funeral_wishes",      key : "funeralWishes",    type : "string" },
		{ column : "other_wishes",        key : "otherWishes",      type : "string" },
		{ column : "status",              key : "status",           type : "string" },
		{ column : "approved_at",         key : "approvedAt",       type : "datetime" },
		{ column : "approved_by_user_id", key : "approvedByUserId", type : "id" },
		{ column : "approved_by_name",    key : "approvedByName",   type : "string" },
		{ column : "approval_note",       key : "approvalNote",     type : "string" },
		{ column : "signed_on",           key : "signedOn",         type : "date" },
		{ column : "signed_at_place",     key : "signedAtPlace",    type : "string" },
		{ column : "witness_names",       key : "witnessNames",     type : "string" },
		{ column : "signing_note",        key : "signingNote",      type : "string" },
		{ column : "signed_document_version_id", key : "signedDocumentVersionId", type : "id" },
		{ column : "retired_on",          key : "retiredOn",        type : "date" },
		{ column : "retired_reason",      key : "retiredReason",    type : "string" },
		{ column : "created_by_user_id",  key : "createdByUserId",  type : "id" },
		{ column : "created_by_name",     key : "createdByName",    type : "string" }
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
			sql &= " AND ( INSTR( x.testator_name, :q ) > 0 OR INSTR( m.matter_number, :q ) > 0 OR INSTR( m.title, :q ) > 0 )";
			params[ "q" ] = { value : arguments.filters.q, cfsqltype : "cf_sql_varchar" };
		}

		return { "sql" : sql, "params" : params };
	}

}
