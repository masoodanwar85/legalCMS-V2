/** What an asset was worth on a day. Insert-only: a later valuation is a new row. */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "estate_valuations";
	variables.ORDER_BY = [ "valued_on" ];
	variables.FIELDS   = [
		{ column : "asset_id",         key : "assetId",        type : "id" },
		{ column : "valued_on",        key : "valuedOn",       type : "date" },
		{ column : "amount",           key : "amount",         type : "money" },
		{ column : "basis",            key : "basis",          type : "string" },
		{ column : "source",           key : "source",         type : "string" },
		{ column : "recorded_by_name", key : "recordedByName", type : "string" }
	];

}
