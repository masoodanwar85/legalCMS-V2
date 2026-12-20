/** What a court asked about an application, and the answer. */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "probate_requisitions";
	variables.ORDER_BY = [ "raised_on" ];
	variables.FIELDS   = [
		{ column : "application_id", key : "applicationId", type : "id" },
		{ column : "raised_on",      key : "raisedOn",      type : "date" },
		{ column : "respond_by",     key : "respondBy",     type : "date" },
		{ column : "details",        key : "details",       type : "string" },
		{ column : "answered_on",    key : "answeredOn",    type : "date" },
		{ column : "answer",         key : "answer",        type : "string" },
		{ column : "deadline_id",    key : "deadlineId",    type : "id" }
	];

}
