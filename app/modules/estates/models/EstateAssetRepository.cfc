/** What the person who died owned. */
component singleton extends="billing.models.BillingRepository" {

	variables.TABLE    = "estate_assets";
	variables.ORDER_BY = [ "created_at" ];
	variables.FIELDS   = [
		{ column : "estate_id",      key : "estateId",      type : "id" },
		{ column : "kind",           key : "kind",          type : "string" },
		{ column : "description",    key : "description",   type : "string" },
		{ column : "reference",      key : "reference",     type : "string" },
		{ column : "in_estate",      key : "inEstate",      type : "bool" },
		{ column : "ownership_note", key : "ownershipNote", type : "string" }
	];

}
