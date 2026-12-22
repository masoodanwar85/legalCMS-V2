/** The files of an entry: the original email, its attachments, and files added by hand. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "communication_files";
	variables.ORDER_BY = [ "id" ];
	variables.FIELDS   = [
		{ column : "communication_id", key : "communicationId", type : "id" },
		{ column : "stored_file_id",   key : "storedFileId",    type : "id" },
		{ column : "role",             key : "role",            type : "string" },
		{ column : "original_name",    key : "originalName",    type : "string" },
		{ column : "not_kept_reason",  key : "notKeptReason",   type : "string" },
		{ column : "document_id",      key : "documentId",      type : "id" },
		{ column : "added_by_user_id", key : "addedByUserId",   type : "id" },
		{ column : "added_by_name",    key : "addedByName",     type : "string" }
	];

	array function forCommunication( required numeric firmId, required numeric communicationId ){
		return listForFirm( arguments.firmId, 0, 0, { "communication_id" : arguments.communicationId } );
	}

}
