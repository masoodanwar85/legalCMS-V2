/** Each version of a matter's costs agreement. See CostsService. */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "cost_agreements";
	variables.ORDER_BY = [ "version_number" ];
	variables.FIELDS   = [
		{ column : "matter_id",                  key : "matterId",               type : "id" },
		{ column : "version_number",             key : "versionNumber",          type : "int" },
		{ column : "title",                      key : "title",                  type : "string" },
		{ column : "status",                     key : "status",                 type : "string" },
		{ column : "document_id",                key : "documentId",             type : "id" },
		{ column : "terms_summary",              key : "termsSummary",           type : "string" },
		{ column : "signed_on",                  key : "signedOn",               type : "date" },
		{ column : "signed_by_name",             key : "signedByName",           type : "string" },
		{ column : "evidence_note",              key : "evidenceNote",           type : "string" },
		{ column : "recorded_signed_by_user_id", key : "recordedSignedByUserId", type : "id" },
		{ column : "recorded_signed_by_name",    key : "recordedSignedByName",   type : "string" },
		{ column : "created_by_user_id",         key : "createdByUserId",        type : "id" },
		{ column : "created_by_name",            key : "createdByName",          type : "string" }
	];

	/**
	 * Mark the matter's signed agreements, other than this one, superseded.
	 * Each moves its version, so an edit made against the old one is stale.
	 */
	function supersedeOthers( required numeric firmId, required numeric matterId, required numeric keepId ){
		variables.query
			.from( variables.TABLE )
			.where( "firm_id", arguments.firmId )
			.where( "matter_id", arguments.matterId )
			.where( "status", "signed" )
			.where( "id", "<>", arguments.keepId )
			.update( {
				"status"     : "superseded",
				"version"    : variables.query.raw( "version + 1" ),
				"updated_at" : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );

		return this;
	}

}
