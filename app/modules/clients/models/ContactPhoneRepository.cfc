/** A contact's phone numbers. See ContactListRepository. */
component singleton extends="clients.models.ContactListRepository" {

	variables.TABLE  = "contact_phones";
	variables.FIELDS = [
		{ column : "kind",   key : "kind" },
		{ column : "number", key : "number" }
	];

}
