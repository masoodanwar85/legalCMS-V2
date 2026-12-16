/** The firm's clauses: reusable wording a template pulls in by its key. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "clauses";
	variables.ORDER_BY = [ "name" ];
	variables.FIELDS   = [
		{ column : "clause_key",            key : "clauseKey",           type : "string" },
		{ column : "name",                  key : "name",                type : "string" },
		{ column : "category",              key : "category",            type : "string" },
		{ column : "is_active",             key : "isActive",            type : "bool" },
		{ column : "latest_version_number", key : "latestVersionNumber", type : "int" }
	];

	struct function findByKey( required numeric firmId, required string clauseKey ){
		var found = listForFirm( arguments.firmId, 1, 0, { "clause_key" : arguments.clauseKey } );

		return found.isEmpty() ? {} : found[ 1 ];
	}

	/**
	 * Take the next version number, locking the row until the transaction
	 * ends so two saves cannot both take the same number. Call inside a
	 * `transaction`.
	 *
	 * @return 0 when the firm has no such row.
	 */
	numeric function takeNextVersionNumber( required numeric firmId, required numeric id ){
		// TABLE is this component's own constant, never input.
		var locked = queryExecute(
			"SELECT `latest_version_number` FROM `#variables.TABLE#` WHERE `id` = :id AND `firm_id` = :firmId FOR UPDATE",
			{
				id     : { value : arguments.id, cfsqltype : "cf_sql_bigint" },
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" }
			}
		);

		if ( !locked.recordCount ) {
			return 0;
		}

		var next = val( locked.latest_version_number ) + 1;

		variables.query
			.from( variables.TABLE )
			.where( "id", arguments.id )
			.where( "firm_id", arguments.firmId )
			.update( {
				"latest_version_number" : { value : next, cfsqltype : "cf_sql_integer" },
				"updated_at"            : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );

		return next;
	}

}
