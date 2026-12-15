/**
 * Enquiries: prospective work, before anyone is a client. See
 * FirmRecordRepository. Parties, consultations and conflict checks have
 * their own repositories.
 */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "enquiries";
	variables.ORDER_BY = [ "received_at" ];
	variables.FIELDS   = [
		{ column : "received_at",       key : "receivedAt",      type : "datetime" },
		{ column : "source",            key : "source",          type : "string" },
		{ column : "summary",           key : "summary",         type : "string" },
		{ column : "practice_area_id",  key : "practiceAreaId",  type : "id" },
		{ column : "matter_type_id",    key : "matterTypeId",    type : "id" },
		{ column : "assigned_staff_id", key : "assignedStaffId", type : "id" },
		{ column : "urgent_date",       key : "urgentDate",      type : "date" },
		{ column : "urgent_note",       key : "urgentNote",      type : "string" },
		{ column : "status",            key : "status",          type : "string" },
		{ column : "outcome_reason",    key : "outcomeReason",   type : "string" },
		{ column : "converted_at",      key : "convertedAt",     type : "datetime" }
	];

	/**
	 * A page of enquiries, newest first.
	 *
	 * @filters status, q (a party's name, email or phone, or the summary)
	 */
	array function search(
		required numeric firmId,
		required struct filters,
		numeric limit  = 25,
		numeric offset = 0
	){
		var records = [];
		var columns = [ "e.id", "e.version", "e.created_at", "e.updated_at" ];

		for ( var definition in variables.FIELDS ) {
			columns.append( "e." & definition.column );
		}

		for ( var row in searchQuery( arguments.firmId, arguments.filters )
			.select( columns )
			.orderBy( "e.received_at", "desc" )
			.orderBy( "e.id", "desc" )
			.limit( arguments.limit )
			.offset( arguments.offset )
			.get() ) {
			records.append( toRecord( row ) );
		}

		return records;
	}

	numeric function countSearch( required numeric firmId, required struct filters ){
		return searchQuery( arguments.firmId, arguments.filters ).count();
	}

	/**
	 * Lock the enquiry row until the caller's transaction ends, and read its
	 * status. Conversion uses this, so two requests to convert one enquiry
	 * run one after the other and the second sees the first's result.
	 *
	 * @return the status, or "" when the firm has no such enquiry.
	 */
	string function lockStatus( required numeric firmId, required numeric id ){
		var rows = queryExecute(
			"SELECT `status` FROM `enquiries` WHERE `id` = :id AND `firm_id` = :firmId FOR UPDATE",
			{
				id     : { value : arguments.id, cfsqltype : "cf_sql_bigint" },
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		);

		return rows.isEmpty() ? "" : rows[ 1 ].status;
	}

	/**
	 * Set the status (and optionally the reason) without a version check:
	 * for the service's own transitions, made after it has checked the
	 * version the caller sent. Still bumps the version.
	 */
	function setStatus(
		required numeric firmId,
		required numeric id,
		required string status,
		string outcomeReason = "",
		boolean converted    = false
	){
		var sql    = "UPDATE `enquiries` SET `status` = :status, `version` = `version` + 1, `updated_at` = :stamp";
		var params = {
			status : { value : arguments.status, cfsqltype : "cf_sql_varchar" },
			stamp  : { value : now(), cfsqltype : "cf_sql_timestamp" },
			id     : { value : arguments.id, cfsqltype : "cf_sql_bigint" },
			firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" }
		};

		if ( len( arguments.outcomeReason ) ) {
			sql &= ", `outcome_reason` = :reason";
			params[ "reason" ] = { value : arguments.outcomeReason, cfsqltype : "cf_sql_varchar" };
		}

		if ( arguments.converted ) {
			sql &= ", `converted_at` = :convertedAt";
			params[ "convertedAt" ] = { value : now(), cfsqltype : "cf_sql_timestamp" };
		}

		queryExecute( sql & " WHERE `id` = :id AND `firm_id` = :firmId", params );

		return this;
	}

	private function searchQuery( required numeric firmId, required struct filters ){
		var q = variables.query.from( "enquiries AS e" ).where( "e.firm_id", arguments.firmId );

		if ( len( arguments.filters.status ?: "" ) ) {
			q.where( "e.status", arguments.filters.status );
		}

		var text = trim( arguments.filters.q ?: "" );

		if ( len( text ) ) {
			var like = "%" & replace( replace( replace( text, "\", "\\", "all" ), "%", "\%", "all" ), "_", "\_", "all" ) & "%";

			q.whereRaw(
				"( e.summary LIKE ? OR EXISTS ( SELECT 1 FROM enquiry_parties p
				     WHERE p.enquiry_id = e.id AND p.firm_id = e.firm_id
				       AND ( CONCAT_WS( ' ', p.given_names, p.family_name ) LIKE ?
				             OR p.organisation_name LIKE ? OR p.email LIKE ? OR p.phone LIKE ? ) ) )",
				[ like, like, like, like, like ]
			);
		}

		return q;
	}

}
