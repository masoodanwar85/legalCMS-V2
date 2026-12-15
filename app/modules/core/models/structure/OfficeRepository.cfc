/**
 * The firm's offices (plan module A01). See FirmRecordRepository.
 */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE  = "firm_offices";
	variables.FIELDS = [
		{ column : "name",      key : "name",     type : "string" },
		{ column : "code",      key : "code",     type : "string" },
		{ column : "street",    key : "street",   type : "string" },
		{ column : "suburb",    key : "suburb",   type : "string" },
		{ column : "state",     key : "state",    type : "string" },
		{ column : "postcode",  key : "postcode", type : "string" },
		{ column : "phone",     key : "phone",    type : "string" },
		{ column : "email",     key : "email",    type : "string" },
		{ column : "is_active", key : "isActive", type : "bool" }
	];

	/** How many staff work from this office: an office in use cannot be deleted. */
	numeric function countUses( required numeric firmId, required numeric id ){
		return variables.query
			.from( "staff_offices" )
			.where( "firm_id", arguments.firmId )
			.where( "office_id", arguments.id )
			.count();
	}

}
