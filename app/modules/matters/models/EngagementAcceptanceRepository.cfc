/** Each client's acceptance of an engagement. Insert-only. See EngagementService. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "engagement_acceptances";
	variables.ORDER_BY = [ "accepted_on" ];
	variables.FIELDS   = [
		{ column : "engagement_id",       key : "engagementId",     type : "id" },
		{ column : "client_id",           key : "clientId",         type : "id" },
		{ column : "client_name",         key : "clientName",       type : "string" },
		{ column : "accepted_on",         key : "acceptedOn",       type : "date" },
		{ column : "acceptance_method",   key : "acceptanceMethod", type : "string" },
		{ column : "accepted_by_name",    key : "acceptedByName",   type : "string" },
		{ column : "authority_note",      key : "authorityNote",    type : "string" },
		{ column : "evidence_note",       key : "evidenceNote",     type : "string" },
		{ column : "recorded_by_user_id", key : "recordedByUserId", type : "id" },
		{ column : "recorded_by_name",    key : "recordedByName",   type : "string" }
	];

}
