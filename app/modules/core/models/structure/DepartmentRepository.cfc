/**
 * The firm's departments or practice groups (plan module A01).
 */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE  = "departments";
	variables.FIELDS = [
		{ column : "name",        key : "name",        type : "string" },
		{ column : "description", key : "description", type : "string" },
		{ column : "is_active",   key : "isActive",    type : "bool" }
	];

	numeric function countUses( required numeric firmId, required numeric id ){
		return variables.query
			.from( "staff_departments" )
			.where( "firm_id", arguments.firmId )
			.where( "department_id", arguments.id )
			.count();
	}

}
