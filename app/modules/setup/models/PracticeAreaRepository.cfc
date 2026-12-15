/**
 * The firm's practice areas. See core's FirmRecordRepository.
 */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE  = "practice_areas";
	variables.FIELDS = [
		{ column : "name",        key : "name",        type : "string" },
		{ column : "code",        key : "code",        type : "string" },
		{ column : "description", key : "description", type : "string" },
		{ column : "is_active",   key : "isActive",    type : "bool" }
	];

	/** How many matter types sit under this area: an area with types cannot be deleted. */
	numeric function countUses( required numeric firmId, required numeric id ){
		return variables.query
			.from( "matter_types" )
			.where( "firm_id", arguments.firmId )
			.where( "practice_area_id", arguments.id )
			.count();
	}

}
