/** Each go at closing a matter. See ClosureService. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "closure_requests";
	variables.ORDER_BY = [ "id" ];
	variables.FIELDS   = [
		{ column : "matter_id",            key : "matterId",          type : "id" },
		{ column : "status",               key : "status",            type : "string" },
		{ column : "outcome",              key : "outcome",           type : "string" },
		{ column : "requested_by_user_id", key : "requestedByUserId", type : "id" },
		{ column : "requested_by_name",    key : "requestedByName",   type : "string" },
		{ column : "decided_at",           key : "decidedAt",         type : "datetime" },
		{ column : "decided_by_user_id",   key : "decidedByUserId",   type : "id" },
		{ column : "decided_by_name",      key : "decidedByName",     type : "string" },
		{ column : "cancelled_reason",     key : "cancelledReason",   type : "string" }
	];

}
