/**
 * The billing tables' shared reads: a matter's rows, the next version number
 * of a matter's numbered records (estimates, agreements), the row in effect on
 * a date (rates, charging rules), and a row lock for a change that must not
 * race.
 */
component extends="core.models.persistence.FirmRecordRepository" {

	array function forMatter( required numeric firmId, required numeric matterId ){
		return listForFirm( arguments.firmId, 0, 0, { "matter_id" : arguments.matterId } );
	}

	/**
	 * The next `version_number` for this matter in this table. Locks the
	 * matter's row until the transaction ends, so two people saving at once
	 * cannot both take the same number. Call inside a `transaction`.
	 */
	numeric function nextVersionNumber( required numeric firmId, required numeric matterId ){
		var params = {
			matterId : { value : arguments.matterId, cfsqltype : "cf_sql_bigint" },
			firmId   : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" }
		};

		queryExecute( "SELECT id FROM matters WHERE id = :matterId AND firm_id = :firmId FOR UPDATE", params );

		var top = queryExecute(
			"SELECT COALESCE( MAX( version_number ), 0 ) AS top FROM `#variables.TABLE#` WHERE matter_id = :matterId AND firm_id = :firmId",
			params
		);

		return val( top.top ) + 1;
	}

	/**
	 * The row in effect on a date: the latest `effective_from` on or before
	 * it, for this filter. `{}` when none has started yet.
	 *
	 * @filters column -> value, from the calling code.
	 */
	struct function inEffectOn( required numeric firmId, required struct filters, required string onDate ){
		var q = variables.query
			.from( variables.TABLE )
			.select( selectColumns() )
			.where( "firm_id", arguments.firmId )
			.where( "effective_from", "<=", { value : arguments.onDate, cfsqltype : "cf_sql_date" } );

		for ( var column in arguments.filters ) {
			q.where( column, arguments.filters[ column ] );
		}

		var row = q.orderBy( "effective_from", "desc" ).first();

		return row.isEmpty() ? {} : toRecord( row );
	}

	/**
	 * Lock a row of this table until the transaction ends, so a second
	 * request changing it waits and then sees the first one's result. Call
	 * inside a `transaction`.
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

}
