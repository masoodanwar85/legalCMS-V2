/** Applications for a grant. See ProbateService. */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "probate_applications";
	variables.ORDER_BY = [ "created_at" ];
	variables.FIELDS   = [
		{ column : "estate_id",           key : "estateId",          type : "id" },
		{ column : "grant_kind",          key : "grantKind",         type : "string" },
		{ column : "applicant_names",     key : "applicantNames",    type : "string" },
		{ column : "court_name",          key : "courtName",         type : "string" },
		{ column : "court_reference",     key : "courtReference",    type : "string" },
		{ column : "notice_published_on", key : "noticePublishedOn", type : "date" },
		{ column : "notice_reference",    key : "noticeReference",   type : "string" },
		{ column : "note",                key : "note",              type : "string" },
		{ column : "status",              key : "status",            type : "string" },
		{ column : "lodged_on",           key : "lodgedOn",          type : "date" },
		{ column : "decided_on",          key : "decidedOn",         type : "date" },
		{ column : "outcome_note",        key : "outcomeNote",       type : "string" }
	];

}
