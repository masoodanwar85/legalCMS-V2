/** Workflows started on matters. See FirmRecordRepository. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "workflow_instances";
	variables.ORDER_BY = [ "id" ];
	variables.FIELDS   = [
		{ column : "matter_id",           key : "matterId",          type : "id" },
		{ column : "workflow_version_id", key : "workflowVersionId", type : "id" },
		{ column : "status",              key : "status",            type : "string" },
		{ column : "started_on",          key : "startedOn",         type : "date" },
		{ column : "started_by",          key : "startedBy",         type : "string" },
		{ column : "finished_at",         key : "finishedAt",        type : "datetime" }
	];

	/**
	 * Lock the instance row for the rest of the transaction and read it as
	 * committed now (a plain read could return the transaction's older snapshot).
	 *
	 * @return { status, version, matterId }, or {} when there is no such instance
	 */
	struct function lockInFirm( required numeric firmId, required numeric id ){
		var rows = queryExecute(
			"SELECT status, version, matter_id FROM workflow_instances WHERE id = :id AND firm_id = :firmId FOR UPDATE",
			{
				id     : { value : arguments.id, cfsqltype : "cf_sql_bigint" },
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		);

		if ( rows.isEmpty() ) {
			return {};
		}

		return { "status" : rows[ 1 ].status, "version" : val( rows[ 1 ].version ), "matterId" : val( rows[ 1 ].matter_id ) };
	}

	array function forMatter( required numeric firmId, required numeric matterId ){
		return listForFirm( arguments.firmId, 0, 0, { "matter_id" : arguments.matterId } );
	}

}
