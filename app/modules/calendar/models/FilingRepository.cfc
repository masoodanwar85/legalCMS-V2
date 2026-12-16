/** Documents filed with the court. See FirmRecordRepository. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "document_filings";
	variables.ORDER_BY = [ "created_at" ];
	variables.FIELDS   = [
		{ column : "proceeding_id",   key : "proceedingId",   type : "id" },
		{ column : "document_title",  key : "documentTitle",  type : "string" },
		{ column : "filed_by",        key : "filedBy",        type : "string" },
		{ column : "method",          key : "filingMethod",   type : "string" },
		{ column : "status",          key : "status",         type : "string" },
		{ column : "lodged_on",       key : "lodgedOn",       type : "date" },
		{ column : "accepted_on",     key : "acceptedOn",     type : "date" },
		{ column : "court_reference", key : "courtReference", type : "string" },
		{ column : "notes",           key : "notes",          type : "string" }
	];

	array function forProceeding( required numeric firmId, required numeric proceedingId ){
		return listForFirm( arguments.firmId, 0, 0, { "proceeding_id" : arguments.proceedingId } );
	}

}
