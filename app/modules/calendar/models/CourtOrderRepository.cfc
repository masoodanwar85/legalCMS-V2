/** Orders made in a proceeding. See FirmRecordRepository. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "court_orders";
	variables.ORDER_BY = [ "made_on" ];
	variables.FIELDS   = [
		{ column : "proceeding_id",    key : "proceedingId",    type : "id" },
		{ column : "hearing_id",       key : "hearingId",       type : "id" },
		{ column : "made_on",          key : "madeOn",          type : "date" },
		{ column : "judicial_officer", key : "judicialOfficer", type : "string" },
		{ column : "kind",             key : "kind",            type : "string" },
		{ column : "summary",          key : "summary",         type : "string" },
		{ column : "order_text",       key : "orderText",       type : "string" },
		{ column : "source_reference", key : "sourceReference", type : "string" }
	];

	array function forProceeding( required numeric firmId, required numeric proceedingId ){
		return listForFirm( arguments.firmId, 0, 0, { "proceeding_id" : arguments.proceedingId } );
	}

}
