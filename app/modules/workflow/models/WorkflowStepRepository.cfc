/**
 * The steps of a workflow version: each becomes a task when the workflow
 * starts on a matter. `checklist` is a JSON list of item labels.
 * See FirmRecordRepository.
 */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "workflow_steps";
	variables.ORDER_BY = [ "sort_order", "id" ];
	variables.FIELDS   = [
		{ column : "workflow_version_id", key : "workflowVersionId", type : "id" },
		{ column : "stage_id",            key : "stageId",           type : "id" },
		{ column : "title",               key : "title",             type : "string" },
		{ column : "description",         key : "description",       type : "string" },
		{ column : "due_offset_days",     key : "dueOffsetDays",     type : "int" },
		{ column : "remind_before_days",  key : "remindBeforeDays",  type : "int" },
		{ column : "escalate_after_days", key : "escalateAfterDays", type : "int" },
		{ column : "assign_role",         key : "assignRole",        type : "string" },
		{ column : "needs_approval",      key : "needsApproval",     type : "bool" },
		{ column : "condition_field_key", key : "conditionFieldKey", type : "string" },
		{ column : "condition_value",     key : "conditionValue",    type : "string" },
		{ column : "checklist",           key : "checklist",         type : "string" },
		{ column : "sort_order",          key : "sortOrder",         type : "int" }
	];

	array function forVersion( required numeric firmId, required numeric versionId ){
		return listForFirm( arguments.firmId, 0, 0, { "workflow_version_id" : arguments.versionId } );
	}

}
