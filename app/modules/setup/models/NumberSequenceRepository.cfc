/**
 * The firm's number sequences: one row per firm and key.
 *
 * Allocation is the one place in the system where two requests racing must
 * never both win, so it is written out in SQL rather than left to qb: lock the
 * row, read it, increment it, all on one connection inside one transaction.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	variables.COLUMNS = "id, sequence_key, prefix, padding, next_value, version, created_at, updated_at";

	/**
	 * Create the firm's row for each key that has none, with the key's
	 * defaults. INSERT IGNORE, so a row that exists (or one a concurrent
	 * request has just created) is left alone. Run outside the allocation
	 * transaction: inserting under a lock is how two first-ever allocations
	 * deadlock.
	 *
	 * @defaults key -> { prefix, padding }
	 */
	function ensure( required numeric firmId, required struct defaults ){
		var existing = queryExecute(
			"SELECT `sequence_key` FROM `number_sequences` WHERE `firm_id` = :firmId",
			{ firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" } },
			{ returntype : "array" }
		).map( ( row ) => row.sequence_key );

		for ( var key in arguments.defaults ) {
			if ( !existing.findNoCase( key ) ) {
				insertDefault( arguments.firmId, key, arguments.defaults[ key ] );
			}
		}

		return this;
	}

	array function listForFirm( required numeric firmId ){
		var rows = queryExecute(
			"SELECT #variables.COLUMNS# FROM `number_sequences` WHERE `firm_id` = :firmId ORDER BY `sequence_key`",
			{ firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" } },
			{ returntype : "array" }
		);
		var records = [];

		for ( var row in rows ) {
			records.append( toRecord( row ) );
		}

		return records;
	}

	/**
	 * @return The record, or an empty struct when the firm has no such row.
	 */
	struct function findInFirm( required numeric firmId, required numeric id ){
		var rows = queryExecute(
			"SELECT #variables.COLUMNS# FROM `number_sequences` WHERE `id` = :id AND `firm_id` = :firmId",
			{
				id     : { value : arguments.id, cfsqltype : "cf_sql_bigint" },
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		);

		return rows.isEmpty() ? {} : toRecord( rows[ 1 ] );
	}

	/**
	 * Take the next value of a sequence and move the counter on.
	 *
	 * The caller must hold a transaction: the row lock taken here is what makes
	 * a concurrent caller wait, and it is released only when that transaction
	 * ends. SetupService.nextNumber() opens it.
	 *
	 * @return { value, prefix, padding }, or an empty struct when the firm has no row for the key.
	 */
	struct function takeNext( required numeric firmId, required string sequenceKey ){
		var rows = queryExecute(
			"
			SELECT `id`, `prefix`, `padding`, `next_value`
			FROM `number_sequences`
			WHERE `firm_id` = :firmId AND `sequence_key` = :sequenceKey
			FOR UPDATE
			",
			{
				firmId      : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				sequenceKey : { value : arguments.sequenceKey, cfsqltype : "cf_sql_varchar" }
			},
			{ returntype : "array" }
		);

		if ( rows.isEmpty() ) {
			return {};
		}

		var row = rows[ 1 ];

		queryExecute(
			"
			UPDATE `number_sequences`
			SET `next_value` = `next_value` + 1, `version` = `version` + 1, `updated_at` = :updatedAt
			WHERE `id` = :id
			",
			{
				id        : { value : row.id, cfsqltype : "cf_sql_bigint" },
				updatedAt : { value : now(), cfsqltype : "cf_sql_timestamp" }
			}
		);

		return {
			"value"   : javacast( "long", row.next_value ),
			"prefix"  : textOf( row, "prefix" ),
			"padding" : javacast( "int", row.padding )
		};
	}

	/** Move the counter forward to this value; never back. */
	function moveTo( required numeric firmId, required string sequenceKey, required numeric nextValue ){
		queryExecute(
			"
			UPDATE `number_sequences`
			SET `next_value` = :nextValue, `version` = `version` + 1, `updated_at` = :updatedAt
			WHERE `firm_id` = :firmId AND `sequence_key` = :sequenceKey AND `next_value` < :nextValue
			",
			{
				nextValue   : { value : arguments.nextValue, cfsqltype : "cf_sql_bigint" },
				updatedAt   : { value : now(), cfsqltype : "cf_sql_timestamp" },
				firmId      : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				sequenceKey : { value : arguments.sequenceKey, cfsqltype : "cf_sql_varchar" }
			}
		);

		return this;
	}

	/**
	 * @data any of prefix, padding, nextValue
	 * @throws Persistence.Stale
	 */
	struct function updateInFirm(
		required numeric firmId,
		required numeric id,
		required numeric version,
		required struct data
	){
		var columns = { "updated_at" : { value : now(), cfsqltype : "cf_sql_timestamp" } };

		if ( structKeyExists( arguments.data, "prefix" ) ) {
			columns[ "prefix" ] = {
				value     : arguments.data.prefix,
				cfsqltype : "cf_sql_varchar",
				null      : !len( arguments.data.prefix )
			};
		}

		if ( structKeyExists( arguments.data, "padding" ) ) {
			columns[ "padding" ] = { value : arguments.data.padding, cfsqltype : "cf_sql_tinyint" };
		}

		if ( structKeyExists( arguments.data, "nextValue" ) ) {
			columns[ "next_value" ] = { value : arguments.data.nextValue, cfsqltype : "cf_sql_bigint" };
		}

		updateVersioned(
			table   = "number_sequences",
			id      = arguments.id,
			version = arguments.version,
			values  = columns
		);

		return findInFirm( arguments.firmId, arguments.id );
	}

	private struct function toRecord( required struct row ){
		return {
			"id"        : javacast( "long", arguments.row.id ),
			"key"       : arguments.row.sequence_key,
			"prefix"    : textOf( arguments.row, "prefix" ),
			"padding"   : javacast( "int", arguments.row.padding ),
			"nextValue" : javacast( "long", arguments.row.next_value ),
			"version"   : javacast( "int", arguments.row.version ),
			"createdAt" : dateTimeFormat( arguments.row.created_at, "iso" ),
			"updatedAt" : dateTimeFormat( arguments.row.updated_at, "iso" )
		};
	}

	/**
	 * INSERT IGNORE of one sequence row. Several first-ever requests for the
	 * same firm can race here, and InnoDB may pick one of the inserts as a
	 * deadlock victim; by then another has created the row, so the victim
	 * simply tries again (and is ignored as a duplicate).
	 */
	private function insertDefault( required numeric firmId, required string sequenceKey, required struct defaults ){
		var stamp = now();

		for ( var attempt = 1; attempt <= 3; attempt++ ) {
			try {
				queryExecute(
					"
					INSERT IGNORE INTO `number_sequences`
						( `firm_id`, `sequence_key`, `prefix`, `padding`, `next_value`, `created_at`, `updated_at` )
					VALUES ( :firmId, :sequenceKey, :prefix, :padding, 1, :createdAt, :updatedAt )
					",
					{
						firmId      : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
						sequenceKey : { value : arguments.sequenceKey, cfsqltype : "cf_sql_varchar" },
						prefix      : {
							value     : arguments.defaults.prefix,
							cfsqltype : "cf_sql_varchar",
							null      : !len( arguments.defaults.prefix )
						},
						padding   : { value : arguments.defaults.padding, cfsqltype : "cf_sql_tinyint" },
						createdAt : { value : stamp, cfsqltype : "cf_sql_timestamp" },
						updatedAt : { value : stamp, cfsqltype : "cf_sql_timestamp" }
					}
				);

				return;
			} catch ( any e ) {
				var text = lCase( ( e.message ?: "" ) & " " & ( e.detail ?: "" ) );

				if ( attempt == 3 || !find( "deadlock", text ) ) {
					rethrow;
				}
			}
		}
	}

	/**
	 * A column that may be NULL. Read through a local first: `isNull()` on a
	 * struct key that is not there is an error in ACF, not `true`.
	 */
	private string function textOf( required struct row, required string column ){
		var raw = structKeyExists( arguments.row, arguments.column ) ? arguments.row[ arguments.column ] : "";

		if ( isNull( raw ) ) {
			return "";
		}

		return raw;
	}

}
