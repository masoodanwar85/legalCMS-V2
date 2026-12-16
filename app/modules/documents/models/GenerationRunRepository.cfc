/**
 * What each generation used: the template version, the clause versions and
 * every merged value, frozen as JSON with its hash, and the hash of the
 * .docx it produced. Insert-only.
 */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "generation_runs";
	variables.ORDER_BY = [ "created_at" ];
	variables.FIELDS   = [
		{ column : "template_version_id", key : "templateVersionId", type : "id" },
		{ column : "matter_id",           key : "matterId",          type : "id" },
		{ column : "document_version_id", key : "documentVersionId", type : "id" },
		{ column : "repeat_of_run_id",    key : "repeatOfRunId",     type : "id" },
		{ column : "snapshot",            key : "snapshot",          type : "string" },
		{ column : "snapshot_sha256",     key : "snapshotSha256",    type : "string" },
		{ column : "output_sha256",       key : "outputSha256",      type : "string" },
		{ column : "created_by_user_id",  key : "createdByUserId",   type : "id" },
		{ column : "created_by_name",     key : "createdByName",     type : "string" }
	];

	struct function forDocumentVersion( required numeric firmId, required numeric versionId ){
		var found = listForFirm( arguments.firmId, 1, 0, { "document_version_id" : arguments.versionId } );

		return found.isEmpty() ? {} : found[ 1 ];
	}

}
