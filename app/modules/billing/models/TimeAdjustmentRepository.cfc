/** Write-ups and write-downs of unbilled time. Insert-only. See TimeService. */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "time_adjustments";
	variables.ORDER_BY = [ "created_at" ];
	variables.FIELDS   = [
		{ column : "time_entry_id",      key : "timeEntryId",     type : "id" },
		{ column : "amount_change",      key : "amountChange",    type : "money" },
		{ column : "reason",             key : "reason",          type : "string" },
		{ column : "created_by_user_id", key : "createdByUserId", type : "id" },
		{ column : "created_by_name",    key : "createdByName",   type : "string" }
	];

	array function forEntry( required numeric firmId, required numeric timeEntryId ){
		return listForFirm( arguments.firmId, 0, 0, { "time_entry_id" : arguments.timeEntryId } );
	}

}
