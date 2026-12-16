/**
 * The versions of a document. Insert-only, but for the approval, which is
 * written once (see `approve`). See DocumentService.
 */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "document_versions";
	variables.ORDER_BY = [ "version_number" ];
	variables.FIELDS   = [
		{ column : "document_id",              key : "documentId",            type : "id" },
		{ column : "version_number",           key : "versionNumber",         type : "int" },
		{ column : "source",                   key : "source",                type : "string" },
		{ column : "restored_from_version_id", key : "restoredFromVersionId", type : "id" },
		{ column : "note",                     key : "note",                  type : "string" },
		{ column : "sha256",                   key : "sha256",                type : "string" },
		{ column : "created_by_user_id",       key : "createdByUserId",       type : "id" },
		{ column : "created_by_name",          key : "createdByName",         type : "string" },
		{ column : "approved_at",              key : "approvedAt",            type : "datetime" },
		{ column : "approved_by_user_id",      key : "approvedByUserId",      type : "id" },
		{ column : "approved_by_name",         key : "approvedByName",        type : "string" },
		{ column : "approved_sha256",          key : "approvedSha256",        type : "string" },
		{ column : "approval_note",            key : "approvalNote",          type : "string" }
	];

	/** Oldest first. */
	array function forDocument( required numeric firmId, required numeric documentId ){
		return listForFirm( arguments.firmId, 0, 0, { "document_id" : arguments.documentId } );
	}

	/**
	 * Record the approval of one version, once. Scoped by firm, and only
	 * where it is not approved already, so a second approval changes nothing.
	 *
	 * @return true when this call approved it.
	 */
	boolean function approve(
		required numeric firmId,
		required numeric id,
		required numeric userId,
		required string userName,
		required string sha256,
		string note = ""
	){
		var stamp   = now();
		var outcome = variables.query
			.from( variables.TABLE )
			.where( "id", arguments.id )
			.where( "firm_id", arguments.firmId )
			.whereNull( "approved_at" )
			.update( {
				"approved_at"         : { value : stamp, cfsqltype : "cf_sql_timestamp" },
				"approved_by_user_id" : { value : arguments.userId, cfsqltype : "cf_sql_bigint" },
				"approved_by_name"    : left( arguments.userName, 150 ),
				"approved_sha256"     : arguments.sha256,
				"approval_note"       : { value : arguments.note, cfsqltype : "cf_sql_varchar", null : !len( arguments.note ) },
				"version"             : variables.query.raw( "`version` + 1" ),
				"updated_at"          : { value : stamp, cfsqltype : "cf_sql_timestamp" }
			} );

		return affectedRows( outcome ) == 1;
	}

}
