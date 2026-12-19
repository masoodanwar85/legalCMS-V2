/** What clients told the firm to do. Insert-only: a change is a new row naming the old one. See InstructionService. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "instructions";
	variables.ORDER_BY = [ "given_on" ];
	variables.FIELDS   = [
		{ column : "matter_id",                 key : "matterId",                type : "id" },
		{ column : "client_id",                 key : "clientId",                type : "id" },
		{ column : "client_name",               key : "clientName",              type : "string" },
		{ column : "given_on",                  key : "givenOn",                 type : "date" },
		{ column : "given_how",                 key : "givenHow",                type : "string" },
		{ column : "given_by_name",             key : "givenByName",             type : "string" },
		{ column : "authority_note",            key : "authorityNote",           type : "string" },
		{ column : "instruction",               key : "instruction",             type : "string" },
		{ column : "supersedes_instruction_id", key : "supersedesInstructionId", type : "id" },
		{ column : "recorded_by_user_id",       key : "recordedByUserId",        type : "id" },
		{ column : "recorded_by_name",          key : "recordedByName",          type : "string" }
	];

}
