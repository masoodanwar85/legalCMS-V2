/** Which stored files make up a document version: its original and a PDF rendition. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "document_version_files";
	variables.ORDER_BY = [ "role" ];
	variables.FIELDS   = [
		{ column : "document_version_id", key : "documentVersionId", type : "id" },
		{ column : "stored_file_id",      key : "storedFileId",      type : "id" },
		{ column : "role",                key : "role",              type : "string" },
		{ column : "original_name",       key : "originalName",      type : "string" }
	];

	array function forVersion( required numeric firmId, required numeric versionId ){
		return listForFirm( arguments.firmId, 0, 0, { "document_version_id" : arguments.versionId } );
	}

}
