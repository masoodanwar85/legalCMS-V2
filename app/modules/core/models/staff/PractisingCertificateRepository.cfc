/**
 * Practising certificates: one row per certificate period, kept as history.
 */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "practising_certificates";
	variables.ORDER_BY = [ "valid_from" ];
	variables.FIELDS   = [
		{ column : "staff_id",           key : "staffId",           type : "id" },
		{ column : "jurisdiction",       key : "jurisdiction",      type : "string" },
		{ column : "category",           key : "category",          type : "string" },
		{ column : "certificate_number", key : "certificateNumber", type : "string" },
		{ column : "conditions",         key : "conditions",        type : "string" },
		{ column : "valid_from",         key : "validFrom",         type : "date" },
		{ column : "valid_to",           key : "validTo",           type : "date" }
	];

	/**
	 * One person's certificates, newest first.
	 */
	array function listForStaff( required numeric firmId, required numeric staffId ){
		var records = [];

		for ( var row in variables.query
			.from( variables.TABLE )
			.select( selectColumns() )
			.where( "firm_id", arguments.firmId )
			.where( "staff_id", arguments.staffId )
			.orderBy( "valid_from", "desc" )
			.orderBy( "id", "desc" )
			.get() ) {
			records.append( toRecord( row ) );
		}

		return records;
	}

}
