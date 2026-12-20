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

	/** How many subtypes, matters and retention periods use it. Deleting it would change how long those files are kept. */
	numeric function countUses( required numeric firmId, required numeric id ){
		var uses = 0;

		for ( var table in [ "matter_subtypes", "matters", "retention_rules" ] ) {
			uses += variables.query
				.newQuery()
				.from( table )
				.where( "firm_id", arguments.firmId )
				.where( "matter_type_id", arguments.id )
				.count();
		}

		return uses;
	}

}
