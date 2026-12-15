/** Reporting groups of matters. See FirmRecordRepository. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "matter_groups";
	variables.ORDER_BY = [ "name" ];
	variables.FIELDS   = [
		{ column : "name",        key : "name",        type : "string" },
		{ column : "description", key : "description", type : "string" }
	];

}
