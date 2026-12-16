/** Court proceedings. A proceeding belongs to one or more matters through `matter_proceedings`. See FirmRecordRepository. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "proceedings";
	variables.ORDER_BY = [ "title" ];
	variables.FIELDS   = [
		{ column : "title",           key : "title",          type : "string" },
		{ column : "court_name",      key : "courtName",      type : "string" },
		{ column : "registry",        key : "registry",       type : "string" },
		{ column : "division",        key : "division",       type : "string" },
		{ column : "file_number",     key : "fileNumber",     type : "string" },
		{ column : "jurisdiction_id", key : "jurisdictionId", type : "id" },
		{ column : "status",          key : "status",         type : "string" },
		{ column : "commenced_on",    key : "commencedOn",    type : "date" },
		{ column : "concluded_on",    key : "concludedOn",    type : "date" },
		{ column : "notes",           key : "notes",          type : "string" }
	];

	/** The proceedings of one matter. */
	array function forMatter( required numeric firmId, required numeric matterId ){
		var found = [];

		for ( var row in queryExecute(
			"SELECT p.* FROM proceedings p
			 JOIN matter_proceedings mp ON mp.proceeding_id = p.id AND mp.firm_id = p.firm_id
			 WHERE p.firm_id = :firmId AND mp.matter_id = :matterId
			 ORDER BY p.title, p.id",
			{
				firmId   : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				matterId : { value : arguments.matterId, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		) ) {
			found.append( toRecord( row ) );
		}

		return found;
	}

	function jurisdictionExists( required numeric id ){
		return queryExecute(
			"SELECT id FROM jurisdictions WHERE id = :id",
			{ id : { value : arguments.id, cfsqltype : "cf_sql_bigint" } },
			{ returntype : "array" }
		).len() > 0;
	}

}
