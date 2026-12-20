/** Executors, trustees and guardians a will names. */
component singleton extends="estates.models.WillPartRepository" {

	variables.TABLE    = "will_appointments";
	variables.ORDER_BY = [ "sort_order" ];
	variables.FIELDS   = [
		{ column : "will_id",     key : "willId",     type : "id" },
		{ column : "role",        key : "role",       type : "string" },
		{ column : "contact_id",  key : "contactId",  type : "id" },
		{ column : "person_name", key : "personName", type : "string" },
		{ column : "note",        key : "note",       type : "string" },
		{ column : "sort_order",  key : "sortOrder",  type : "int" }
	];

}
