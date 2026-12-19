/** Every closing of a matter and its reopening, numbered. Kept for good. See ClosureService. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "matter_closure_cycles";
	variables.ORDER_BY = [ "cycle_number" ];
	variables.FIELDS   = [
		{ column : "matter_id",           key : "matterId",         type : "id" },
		{ column : "cycle_number",        key : "cycleNumber",      type : "int" },
		{ column : "closure_request_id",  key : "closureRequestId", type : "id" },
		{ column : "closed_on",           key : "closedOn",         type : "date" },
		{ column : "closed_by_user_id",   key : "closedByUserId",   type : "id" },
		{ column : "closed_by_name",      key : "closedByName",     type : "string" },
		{ column : "reopened_on",         key : "reopenedOn",       type : "date" },
		{ column : "reopened_by_user_id", key : "reopenedByUserId", type : "id" },
		{ column : "reopened_by_name",    key : "reopenedByName",   type : "string" },
		{ column : "reopened_reason",     key : "reopenedReason",   type : "string" }
	];

	array function forMatter( required numeric firmId, required numeric matterId ){
		return listForFirm( arguments.firmId, 0, 0, { "matter_id" : arguments.matterId } );
	}

}
