/** Appointments and meetings, for a matter or for the firm. See FirmRecordRepository. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "calendar_events";
	variables.ORDER_BY = [ "starts_on", "starts_time" ];
	variables.FIELDS   = [
		{ column : "matter_id",   key : "matterId",    type : "id" },
		{ column : "staff_id",    key : "staffId",     type : "id" },
		{ column : "kind",        key : "kind",        type : "string" },
		{ column : "title",       key : "title",       type : "string" },
		{ column : "description", key : "description", type : "string" },
		{ column : "location",    key : "location",    type : "string" },
		{ column : "starts_on",   key : "startsOn",    type : "date" },
		{ column : "starts_time", key : "startsTime",  type : "string" },
		{ column : "ends_on",     key : "endsOn",      type : "date" },
		{ column : "ends_time",   key : "endsTime",    type : "string" },
		{ column : "timezone",    key : "timezone",    type : "string" }
	];

}
