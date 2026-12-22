/** Who an email, call or file note was with: names and addresses as they were then. Insert-only. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "communication_participants";
	variables.ORDER_BY = [ "id" ];
	variables.FIELDS   = [
		{ column : "communication_id", key : "communicationId", type : "id" },
		{ column : "role",             key : "role",            type : "string" },
		{ column : "name",             key : "name",            type : "string" },
		{ column : "address",          key : "address",         type : "string" },
		{ column : "contact_id",       key : "contactId",       type : "id" }
	];

	array function forCommunication( required numeric firmId, required numeric communicationId ){
		return listForFirm( arguments.firmId, 0, 0, { "communication_id" : arguments.communicationId } );
	}

}
