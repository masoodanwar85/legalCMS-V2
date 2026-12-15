/** The items to tick off on a task. See FirmRecordRepository. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "task_checklists";
	variables.ORDER_BY = [ "sort_order", "id" ];
	variables.FIELDS   = [
		{ column : "task_id",    key : "taskId",    type : "id" },
		{ column : "label",      key : "label",     type : "string" },
		{ column : "is_done",    key : "isDone",    type : "bool" },
		{ column : "done_at",    key : "doneAt",    type : "datetime" },
		{ column : "done_by",    key : "doneBy",    type : "string" },
		{ column : "sort_order", key : "sortOrder", type : "int" }
	];

	array function forTask( required numeric firmId, required numeric taskId ){
		return listForFirm( arguments.firmId, 0, 0, { "task_id" : arguments.taskId } );
	}

}
