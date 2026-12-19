/** The law practice's trust accounts. See TrustAccountService. */
component singleton extends="trust.models.TrustRepository" {

	variables.TABLE    = "trust_accounts";
	variables.ORDER_BY = [ "account_name" ];
	variables.FIELDS   = [
		{ column : "account_kind",       key : "accountKind",     type : "string" },
		{ column : "account_name",       key : "accountName",     type : "string" },
		{ column : "institution_name",   key : "institutionName", type : "string" },
		{ column : "bsb",                key : "bsb",             type : "string" },
		{ column : "account_number",     key : "accountNumber",   type : "string" },
		{ column : "opened_on",          key : "openedOn",        type : "date" },
		{ column : "closed_on",          key : "closedOn",        type : "date" },
		{ column : "status",             key : "status",          type : "string" },
		{ column : "note",               key : "note",            type : "string" },
		{ column : "created_by_user_id", key : "createdByUserId", type : "id" },
		{ column : "created_by_name",    key : "createdByName",   type : "string" }
	];

	/**
	 * The day each account's records start here, by account id: the day it was
	 * added, or its first transaction when that is dated earlier.
	 */
	struct function recordsStart( required numeric firmId ){
		var found = {};

		for ( var row in queryExecute(
			"SELECT a.id, a.created_at, MIN( x.transaction_date ) AS first_on
			 FROM trust_accounts a
			 LEFT JOIN trust_transactions x ON x.trust_account_id = a.id AND x.firm_id = a.firm_id
			 WHERE a.firm_id = :firmId GROUP BY a.id, a.created_at",
			{ firmId : idParam( arguments.firmId ) },
			{ returntype : "array" }
		) ) {
			var added   = dateTimeFormat( row.created_at, "yyyy-mm-dd", "Australia/Sydney" );
			var firstOn = len( textOf( row, "first_on" ) ) ? dateFormat( row.first_on, "yyyy-mm-dd" ) : added;

			found[ row.id ] = compare( firstOn, added ) < 0 ? firstOn : added;
		}

		return found;
	}

}
