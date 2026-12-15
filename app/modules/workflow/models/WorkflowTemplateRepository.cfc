/** A firm's workflow templates. See FirmRecordRepository. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "workflow_templates";
	variables.ORDER_BY = [ "name" ];
	variables.FIELDS   = [
		{ column : "name",           key : "name",         type : "string" },
		{ column : "description",    key : "description",  type : "string" },
		{ column : "matter_type_id", key : "matterTypeId", type : "id" },
		{ column : "is_active",      key : "isActive",     type : "bool" }
	];

}
