/** Grants made on an estate, with or without an application here. */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "probate_grants";
	variables.ORDER_BY = [ "granted_on" ];
	variables.FIELDS   = [
		{ column : "estate_id",       key : "estateId",       type : "id" },
		{ column : "application_id",  key : "applicationId",  type : "id" },
		{ column : "grant_kind",      key : "grantKind",      type : "string" },
		{ column : "granted_on",      key : "grantedOn",      type : "date" },
		{ column : "granted_to",      key : "grantedTo",      type : "string" },
		{ column : "court_name",      key : "courtName",      type : "string" },
		{ column : "grant_reference", key : "grantReference", type : "string" },
		{ column : "note",            key : "note",           type : "string" }
	];

}
