/** The document versions showing a client's acceptance of an engagement. See EngagementDocumentService. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "engagement_documents";
	variables.ORDER_BY = [ "id" ];
	variables.FIELDS   = [
		{ column : "acceptance_id",       key : "acceptanceId",      type : "id" },
		{ column : "document_version_id", key : "documentVersionId", type : "id" },
		{ column : "attached_by_user_id", key : "attachedByUserId",  type : "id" },
		{ column : "attached_by_name",    key : "attachedByName",    type : "string" }
	];

	/** The links of these acceptances, oldest first, with the document and its version number. */
	array function forAcceptances( required numeric firmId, required array acceptanceIds ){
		var found = [];

		if ( arguments.acceptanceIds.isEmpty() ) {
			return found;
		}

		for ( var row in queryExecute(
			"SELECT ed.id, ed.acceptance_id, ed.document_version_id, ed.attached_by_name, ed.created_at,
			        v.version_number, d.id AS document_id, d.title, d.matter_id
			 FROM engagement_documents ed
			 JOIN document_versions v ON v.id = ed.document_version_id AND v.firm_id = ed.firm_id
			 JOIN documents d ON d.id = v.document_id AND d.firm_id = v.firm_id
			 WHERE ed.firm_id = :firmId AND ed.acceptance_id IN ( :ids )
			 ORDER BY ed.id",
			{
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				ids    : { value : arguments.acceptanceIds.toList(), cfsqltype : "cf_sql_bigint", list : true }
			},
			{ returntype : "array" }
		) ) {
			found.append( {
				"id"                : javacast( "long", row.id ),
				"acceptanceId"      : javacast( "long", row.acceptance_id ),
				"documentId"        : javacast( "long", row.document_id ),
				"documentVersionId" : javacast( "long", row.document_version_id ),
				"versionNumber"     : javacast( "int", row.version_number ),
				"title"             : row.title,
				"matterId"          : javacast( "long", row.matter_id ),
				"attachedByName"    : row.attached_by_name,
				"createdAt"         : dateTimeFormat( row.created_at, "iso" )
			} );
		}

		return found;
	}

}
