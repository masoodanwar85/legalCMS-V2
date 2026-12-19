/** What was found when closing a matter, and why each open point was all right. See ClosureService. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "closure_checks";
	variables.ORDER_BY = [ "sort_order" ];
	variables.FIELDS   = [
		{ column : "closure_request_id", key : "closureRequestId", type : "id" },
		{ column : "check_key",          key : "checkKey",         type : "string" },
		{ column : "label",              key : "label",            type : "string" },
		{ column : "result",             key : "result",           type : "string" },
		{ column : "detail",             key : "detail",           type : "string" },
		{ column : "state",              key : "state",            type : "string" },
		{ column : "counted_matter_ids", key : "countedMatterIds", type : "string" },
		{ column : "sort_order",         key : "sortOrder",        type : "int" },
		{ column : "note",               key : "note",             type : "string" },
		{ column : "noted_by_user_id",   key : "notedByUserId",    type : "id" },
		{ column : "noted_by_name",      key : "notedByName",      type : "string" }
	];

	array function forRequest( required numeric firmId, required numeric requestId ){
		return listForFirm( arguments.firmId, 0, 0, { "closure_request_id" : arguments.requestId } );
	}

}
