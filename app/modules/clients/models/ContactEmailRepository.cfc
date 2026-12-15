/** A contact's email addresses. See ContactListRepository. */
component singleton extends="clients.models.ContactListRepository" {

	variables.TABLE  = "contact_emails";
	variables.FIELDS = [
		{ column : "kind",  key : "kind" },
		{ column : "email", key : "email" }
	];

}
