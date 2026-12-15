/** A firm's matter stages. See FirmRecordRepository. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "matter_stages";
	variables.ORDER_BY = [ "sort_order", "name" ];
	variables.FIELDS   = [
		{ column : "matter_type_id", key : "matterTypeId", type : "id" },
		{ column : "name",           key : "name",         type : "string" },
		{ column : "sort_order",     key : "sortOrder",    type : "int" },
		{ column : "is_active",      key : "isActive",     type : "bool" }
	];

}
