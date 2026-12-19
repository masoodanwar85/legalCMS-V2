/**
 * What the trust tables share: a row lock for a change that must not race,
 * and reading a raw column as text.
 */
component extends="core.models.persistence.FirmRecordRepository" {

	/**
	 * Lock a row of this table until the transaction ends. Call inside a
	 * `transaction`.
	 *
	 * @return false when the firm has no such row.
	 */
	boolean function lockRow( required numeric firmId, required numeric id ){
		var found = queryExecute(
			"SELECT id FROM `#variables.TABLE#` WHERE id = :id AND firm_id = :firmId FOR UPDATE",
			{
				id     : { value : arguments.id, cfsqltype : "cf_sql_bigint" },
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" }
			}
		);

		return found.recordCount > 0;
	}

	/** A column of a raw row as text, "" when missing or NULL. */
	private string function textOf( required struct row, required string column ){
		if ( !structKeyExists( arguments.row, arguments.column ) ) {
			return "";
		}

		var value = arguments.row[ arguments.column ];

		return isNull( value ) ? "" : toString( value );
	}

	private struct function idParam( required numeric value ){
		return { value : arguments.value, cfsqltype : "cf_sql_bigint" };
	}

	private struct function dateParam( required string value ){
		return { value : arguments.value, cfsqltype : "cf_sql_date" };
	}

}
