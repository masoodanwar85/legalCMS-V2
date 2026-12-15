/**
 * Default a new firm to Sydney time and Australian English.
 *
 * The product is for Australian (initially NSW) practices, so `UTC` / `en_US`
 * was the wrong default: every firm would have had to change it, and one that
 * did not would show court dates in the wrong zone. Timestamps are still stored
 * in UTC; this is only the zone a firm's dates are presented and entered in.
 *
 * Existing rows are left alone. A firm that already chose a zone keeps it, and
 * rewriting rows that happen to hold the old default cannot tell "never chose"
 * from "chose UTC".
 */
component {

	function up( schema, qb ){
		queryExecute(
			"
			ALTER TABLE `firms`
				ALTER COLUMN `timezone` SET DEFAULT 'Australia/Sydney',
				ALTER COLUMN `locale`   SET DEFAULT 'en_AU'
			",
			{},
			arguments.schema.getDefaultOptions()
		);
	}

	function down( schema, qb ){
		queryExecute(
			"
			ALTER TABLE `firms`
				ALTER COLUMN `timezone` SET DEFAULT 'UTC',
				ALTER COLUMN `locale`   SET DEFAULT 'en_US'
			",
			{},
			arguments.schema.getDefaultOptions()
		);
	}

}
