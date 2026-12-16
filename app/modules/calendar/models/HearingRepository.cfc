/** A proceeding's listings. An adjournment keeps the old one and links the new. See FirmRecordRepository. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "hearings";
	variables.ORDER_BY = [ "listed_on", "listed_time" ];
	variables.FIELDS   = [
		{ column : "proceeding_id",             key : "proceedingId",           type : "id" },
		{ column : "kind",                      key : "kind",                   type : "string" },
		{ column : "listed_on",                 key : "listedOn",               type : "date" },
		{ column : "listed_time",               key : "listedTime",             type : "string" },
		{ column : "timezone",                  key : "timezone",               type : "string" },
		{ column : "location",                  key : "location",               type : "string" },
		{ column : "judicial_officer",          key : "judicialOfficer",        type : "string" },
		{ column : "appearing_staff_id",        key : "appearingStaffId",       type : "id" },
		{ column : "status",                    key : "status",                 type : "string" },
		{ column : "adjourned_from_hearing_id", key : "adjournedFromHearingId", type : "id" },
		{ column : "adjournment_reason",        key : "adjournmentReason",      type : "string" },
		{ column : "outcome",                   key : "outcome",                type : "string" }
	];

	array function forProceeding( required numeric firmId, required numeric proceedingId ){
		return listForFirm( arguments.firmId, 0, 0, { "proceeding_id" : arguments.proceedingId } );
	}

}
