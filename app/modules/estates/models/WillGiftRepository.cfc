/** Particular gifts in a will. */
component singleton extends="estates.models.WillPartRepository" {

	variables.TABLE    = "will_gifts";
	variables.ORDER_BY = [ "sort_order" ];
	variables.FIELDS   = [
		{ column : "will_id",        key : "willId",        type : "id" },
		{ column : "kind",           key : "kind",          type : "string" },
		{ column : "description",    key : "description",   type : "string" },
		{ column : "amount",         key : "amount",        type : "money" },
		{ column : "contact_id",     key : "contactId",     type : "id" },
		{ column : "recipient_name", key : "recipientName", type : "string" },
		{ column : "condition_text", key : "conditionText", type : "string" },
		{ column : "if_fails",       key : "ifFails",       type : "string" },
		{ column : "sort_order",     key : "sortOrder",     type : "int" }
	];

}
