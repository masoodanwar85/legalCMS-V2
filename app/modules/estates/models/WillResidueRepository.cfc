/** Shares of what is left after the gifts in a will. */
component singleton extends="estates.models.WillPartRepository" {

	variables.TABLE    = "will_residue_shares";
	variables.ORDER_BY = [ "sort_order" ];
	variables.FIELDS   = [
		{ column : "will_id",           key : "willId",           type : "id" },
		{ column : "contact_id",        key : "contactId",        type : "id" },
		{ column : "recipient_name",    key : "recipientName",    type : "string" },
		{ column : "share_numerator",   key : "shareNumerator",   type : "int" },
		{ column : "share_denominator", key : "shareDenominator", type : "int" },
		{ column : "condition_text",    key : "conditionText",    type : "string" },
		{ column : "if_fails",          key : "ifFails",          type : "string" },
		{ column : "sort_order",        key : "sortOrder",        type : "int" }
	];

}
