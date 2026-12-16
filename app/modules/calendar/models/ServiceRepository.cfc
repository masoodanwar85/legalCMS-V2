/** Documents served on other parties. See FirmRecordRepository. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "document_services";
	variables.ORDER_BY = [ "served_on" ];
	variables.FIELDS   = [
		{ column : "proceeding_id",    key : "proceedingId",   type : "id" },
		{ column : "filing_id",        key : "filingId",       type : "id" },
		{ column : "document_title",   key : "documentTitle",  type : "string" },
		{ column : "served_on_id",     key : "servedOnId",     type : "id" },
		{ column : "served_on_name",   key : "servedOnName",   type : "string" },
		{ column : "method",           key : "serviceMethod",  type : "string" },
		{ column : "served_on",        key : "servedOn",       type : "date" },
		{ column : "served_time",      key : "servedTime",     type : "string" },
		{ column : "served_by",        key : "servedBy",       type : "string" },
		{ column : "proof_of_service", key : "proofOfService", type : "string" },
		{ column : "notes",            key : "notes",          type : "string" }
	];

	array function forProceeding( required numeric firmId, required numeric proceedingId ){
		return listForFirm( arguments.firmId, 0, 0, { "proceeding_id" : arguments.proceedingId } );
	}

}
