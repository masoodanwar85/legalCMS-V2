/**
 * Consultations held about an enquiry. See FirmRecordRepository.
 */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "consultations";
	variables.ORDER_BY = [ "held_at" ];
	variables.FIELDS   = [
		{ column : "enquiry_id",       key : "enquiryId",       type : "id" },
		{ column : "held_at",          key : "heldAt",          type : "datetime" },
		{ column : "duration_minutes", key : "durationMinutes", type : "int" },
		{ column : "staff_id",         key : "staffId",         type : "id" },
		{ column : "notes",            key : "notes",           type : "string" }
	];

}
