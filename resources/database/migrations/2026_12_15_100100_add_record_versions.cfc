/**
 * A version number on the records people edit, so a stale edit is refused.
 *
 * Without it, two administrators who open the same user and both save get
 * last-write-wins: the first person's change disappears and nobody is told.
 * With it, each PATCH sends back the `version` it was made against, the
 * update only applies `WHERE version = ?`, and a mismatch answers 409 `stale`.
 *
 * A counter rather than `updated_at`: `DATETIME` has one-second resolution, so
 * two saves within the same second would compare equal.
 */
component {

	variables.TABLES = [ "firms", "users", "roles" ];

	function up( schema, qb ){
		for ( var table in variables.TABLES ) {
			// Beside the other state columns; roles have no `status`.
			var after = table == "roles" ? "description" : "status";

			queryExecute(
				"ALTER TABLE `#table#` ADD COLUMN `version` INT UNSIGNED NOT NULL DEFAULT 1 AFTER `#after#`",
				{},
				arguments.schema.getDefaultOptions()
			);
		}
	}

	function down( schema, qb ){
		for ( var table in variables.TABLES ) {
			queryExecute(
				"ALTER TABLE `#table#` DROP COLUMN `version`",
				{},
				arguments.schema.getDefaultOptions()
			);
		}
	}

}
