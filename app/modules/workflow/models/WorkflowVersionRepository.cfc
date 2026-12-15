/** Numbered versions of a workflow template. See FirmRecordRepository. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "workflow_versions";
	variables.ORDER_BY = [ "version_number" ];
	variables.FIELDS   = [
		{ column : "template_id",    key : "templateId",    type : "id" },
		{ column : "version_number", key : "versionNumber", type : "int" },
		{ column : "status",         key : "status",        type : "string" },
		{ column : "notes",          key : "notes",         type : "string" },
		{ column : "published_at",   key : "publishedAt",   type : "datetime" },
		{ column : "published_by",   key : "publishedBy",   type : "string" }
	];

	array function forTemplate( required numeric firmId, required numeric templateId ){
		return listForFirm( arguments.firmId, 0, 0, { "template_id" : arguments.templateId } );
	}

	/** The template's published version, or {} when it has none. */
	struct function publishedOf( required numeric firmId, required numeric templateId ){
		var found = {};

		for ( var candidate in forTemplate( arguments.firmId, arguments.templateId ) ) {
			if ( candidate.status == "published" ) {
				found = candidate;
			}
		}

		return found;
	}

	/** Whether any matter has started a version of this template. */
	boolean function templateInUse( required numeric firmId, required numeric templateId ){
		return !queryExecute(
			"SELECT i.id FROM workflow_instances i
			 JOIN workflow_versions v ON v.id = i.workflow_version_id AND v.firm_id = i.firm_id
			 WHERE v.template_id = :templateId AND v.firm_id = :firmId LIMIT 1",
			{
				templateId : { value : arguments.templateId, cfsqltype : "cf_sql_bigint" },
				firmId     : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		).isEmpty();
	}

}
