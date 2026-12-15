/**
 * The firm's matter subtypes, each under one matter type.
 */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE  = "matter_subtypes";
	variables.FIELDS = [
		{ column : "matter_type_id", key : "matterTypeId", type : "id" },
		{ column : "name",           key : "name",         type : "string" },
		{ column : "code",           key : "code",         type : "string" },
		{ column : "description",    key : "description",  type : "string" },
		{ column : "is_active",      key : "isActive",     type : "bool" }
	];

	/** Nothing refers to a subtype yet. Matters will, in their group. */
	numeric function countUses( required numeric firmId, required numeric id ){
		return 0;
	}

}
