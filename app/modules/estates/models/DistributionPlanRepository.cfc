/** Plans to pay beneficiaries. See DistributionService. */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "estate_distribution_plans";
	variables.ORDER_BY = [ "plan_number" ];
	variables.FIELDS   = [
		{ column : "estate_id",             key : "estateId",            type : "id" },
		{ column : "plan_number",           key : "planNumber",          type : "int" },
		{ column : "title",                 key : "title",               type : "string" },
		{ column : "reserve_amount",        key : "reserveAmount",       type : "money" },
		{ column : "reserve_reason",        key : "reserveReason",       type : "string" },
		{ column : "status",                key : "status",              type : "string" },
		{ column : "available_at_approval", key : "availableAtApproval", type : "money" },
		{ column : "approved_on",           key : "approvedOn",          type : "date" },
		{ column : "approved_by_user_id",   key : "approvedByUserId",    type : "id" },
		{ column : "approved_by_name",      key : "approvedByName",      type : "string" },
		{ column : "approval_note",         key : "approvalNote",        type : "string" },
		{ column : "created_by_name",       key : "createdByName",       type : "string" }
	];

	/** Call while holding the estate's row lock. */
	numeric function nextNumber( required numeric firmId, required numeric estateId ){
		return listForFirm( arguments.firmId, 0, 0, { "estate_id" : arguments.estateId } ).len() + 1;
	}

}
