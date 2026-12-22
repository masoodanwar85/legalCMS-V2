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

	/**
	 * Certificates of active staff that end on or before a day and have not
	 * been renewed: no later one for the same person and jurisdiction.
	 *
	 * @throughDay yyyy-mm-dd
	 * @return [ { id, staffId, userId (0 for no login), staffName, jurisdiction, category, validTo } ], soonest first
	 */
	array function endingBy( required numeric firmId, required string throughDay ){
		return queryExecute(
			"SELECT c.id, c.staff_id, c.jurisdiction, c.category, c.valid_to, s.user_id,
			        CONCAT( COALESCE( NULLIF( s.preferred_name, '' ), s.first_name ), ' ', s.last_name ) AS staff_name
			   FROM practising_certificates c
			   JOIN staff s ON s.id = c.staff_id AND s.firm_id = c.firm_id
			  WHERE c.firm_id = :firmId AND s.status = 'active' AND c.valid_to <= :throughDay
			    AND NOT EXISTS ( SELECT 1 FROM practising_certificates later
			                      WHERE later.firm_id = c.firm_id AND later.staff_id = c.staff_id
			                        AND later.jurisdiction = c.jurisdiction
			                        AND ( later.valid_to > c.valid_to OR ( later.valid_to = c.valid_to AND later.id > c.id ) ) )
			  ORDER BY c.valid_to, c.id",
			{
				firmId     : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				throughDay : { value : arguments.throughDay, cfsqltype : "cf_sql_date" }
			},
			{ returntype : "array" }
		).map( ( row ) => {
			return {
				"id"           : javacast( "long", row.id ),
				"staffId"      : javacast( "long", row.staff_id ),
				"userId"       : javacast( "long", val( row.user_id ?: 0 ) ),
				"staffName"    : row.staff_name,
				"jurisdiction" : row.jurisdiction,
				"category"     : row.category ?: "",
				"validTo"      : dateFormat( row.valid_to, "yyyy-mm-dd" )
			};
		} );
	}

}
