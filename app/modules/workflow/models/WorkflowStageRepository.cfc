/** Stages of a workflow version. See FirmRecordRepository. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "workflow_stages";
	variables.ORDER_BY = [ "sort_order", "id" ];
	variables.FIELDS   = [
		{ column : "workflow_version_id", key : "workflowVersionId", type : "id" },
		{ column : "name",                key : "name",              type : "string" },
		{ column : "sort_order",          key : "sortOrder",         type : "int" }
	];

	array function forVersion( required numeric firmId, required numeric versionId ){
		return listForFirm( arguments.firmId, 0, 0, { "workflow_version_id" : arguments.versionId } );
	}

}
