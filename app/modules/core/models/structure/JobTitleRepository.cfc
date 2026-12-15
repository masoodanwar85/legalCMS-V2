/**
 * The firm's job titles (plan module A02). A job title is what someone is
 * called; what they may do is their role, and the two are deliberately apart.
 */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE  = "job_titles";
	variables.FIELDS = [
		{ column : "name",        key : "name",        type : "string" },
		{ column : "description", key : "description", type : "string" },
		{ column : "is_active",   key : "isActive",    type : "bool" }
	];

	numeric function countUses( required numeric firmId, required numeric id ){
		return variables.query
			.from( "staff" )
			.where( "firm_id", arguments.firmId )
			.where( "job_title_id", arguments.id )
			.count();
	}

}
