/** The documents of a matter. See DocumentService. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "documents";
	variables.ORDER_BY = [ "title" ];
	variables.FIELDS   = [
		{ column : "matter_id",             key : "matterId",            type : "id" },
		{ column : "title",                 key : "title",               type : "string" },
		{ column : "kind",                  key : "kind",                type : "string" },
		{ column : "category",              key : "category",            type : "string" },
		{ column : "status",                key : "status",              type : "string" },
		{ column : "related_document_id",   key : "relatedDocumentId",   type : "id" },
		{ column : "latest_version_number", key : "latestVersionNumber", type : "int" },
		{ column : "description",           key : "description",         type : "string" },
		{ column : "created_by_user_id",    key : "createdByUserId",     type : "id" },
		{ column : "created_by_name",       key : "createdByName",       type : "string" }
	];

	array function forMatter( required numeric firmId, required numeric matterId ){
		return listForFirm( arguments.firmId, 0, 0, { "matter_id" : arguments.matterId } );
	}

	/**
	 * Take the next version number of a document, locking its row until the
	 * transaction ends so two uploads cannot both take the same number.
	 * Call inside a `transaction`.
	 *
	 * @return 0 when the firm has no such document.
	 */
	numeric function takeNextVersionNumber( required numeric firmId, required numeric documentId ){
		var locked = queryExecute(
			"SELECT `latest_version_number` FROM `documents` WHERE `id` = :id AND `firm_id` = :firmId FOR UPDATE",
			{
				id     : { value : arguments.documentId, cfsqltype : "cf_sql_bigint" },
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" }
			}
		);

		if ( !locked.recordCount ) {
			return 0;
		}

		var next = val( locked.latest_version_number ) + 1;

		variables.query
			.from( variables.TABLE )
			.where( "id", arguments.documentId )
			.where( "firm_id", arguments.firmId )
			.update( {
				"latest_version_number" : { value : next, cfsqltype : "cf_sql_integer" },
				"updated_at"            : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );

		return next;
	}

}
