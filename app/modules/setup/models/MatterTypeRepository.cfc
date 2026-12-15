/**
 * The firm's matter types, each under one practice area.
 */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE  = "matter_types";
	variables.FIELDS = [
		{ column : "practice_area_id", key : "practiceAreaId", type : "id" },
		{ column : "name",             key : "name",           type : "string" },
		{ column : "code",             key : "code",           type : "string" },
		{ column : "description",      key : "description",    type : "string" },
		{ column : "is_active",        key : "isActive",       type : "bool" }
	];

	/** How many subtypes it has. Matters will count here too once they exist. */
	numeric function countUses( required numeric firmId, required numeric id ){
		return variables.query
			.from( "matter_subtypes" )
			.where( "firm_id", arguments.firmId )
			.where( "matter_type_id", arguments.id )
			.count();
	}

}
