/** A contact's addresses. See ContactListRepository. */
component singleton extends="clients.models.ContactListRepository" {

	variables.TABLE  = "contact_addresses";
	variables.FIELDS = [
		{ column : "kind",     key : "kind" },
		{ column : "line1",    key : "line1" },
		{ column : "line2",    key : "line2" },
		{ column : "suburb",   key : "suburb" },
		{ column : "state",    key : "state" },
		{ column : "postcode", key : "postcode" },
		{ column : "country",  key : "country" }
	];

}
