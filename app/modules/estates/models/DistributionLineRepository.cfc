/** Each beneficiary's amount in a distribution plan. */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "estate_distribution_lines";
	variables.ORDER_BY = [ "id" ];
	variables.FIELDS   = [
		{ column : "plan_id",        key : "planId",        type : "id" },
		{ column : "entitlement_id", key : "entitlementId", type : "id" },
		{ column : "amount",         key : "amount",        type : "money" }
	];

	/** Make these the plan's only lines. Call inside a `transaction`. */
	function replaceAll( required numeric firmId, required numeric planId, required array rows ){
		variables.query
			.from( variables.TABLE )
			.where( "firm_id", arguments.firmId )
			.where( "plan_id", arguments.planId )
			.delete();

		for ( var row in arguments.rows ) {
			this.insert( arguments.firmId, { "planId" : arguments.planId, "entitlementId" : row.entitlementId, "amount" : row.amount } );
		}
	}

}
