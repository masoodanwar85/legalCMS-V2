/** What a court order requires, each with the page it comes from. See FirmRecordRepository. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "court_order_obligations";
	variables.ORDER_BY = [ "sort_order" ];
	variables.FIELDS   = [
		{ column : "court_order_id",      key : "courtOrderId",     type : "id" },
		{ column : "description",         key : "description",      type : "string" },
		{ column : "page_reference",      key : "pageReference",    type : "string" },
		{ column : "obliged_party",       key : "obligedParty",     type : "string" },
		{ column : "due_on",              key : "dueOn",            type : "date" },
		{ column : "due_time",            key : "dueTime",          type : "string" },
		{ column : "timezone",            key : "timezone",         type : "string" },
		{ column : "recorded_by_user_id", key : "recordedByUserId", type : "id" },
		{ column : "verified_by_user_id", key : "verifiedByUserId", type : "id" },
		{ column : "verified_by",         key : "verifiedBy",       type : "string" },
		{ column : "verified_at",         key : "verifiedAt",       type : "datetime" },
		{ column : "deadline_id",         key : "deadlineId",       type : "id" },
		{ column : "sort_order",          key : "sortOrder",        type : "int" }
	];

	array function forOrder( required numeric firmId, required numeric orderId ){
		return listForFirm( arguments.firmId, 0, 0, { "court_order_id" : arguments.orderId } );
	}

}
