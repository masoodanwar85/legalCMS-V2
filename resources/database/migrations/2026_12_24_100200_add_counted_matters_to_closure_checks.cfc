/**
 * Which other matters a closing check counted (an open sub-matter, a matter
 * sharing a proceeding), as a comma list of ids. Never shown: if one is later
 * hidden from a reader by an ethical wall, the finding is hidden from them too.
 */
component {

	function up( schema, qb ){
		queryExecute(
			"ALTER TABLE `closure_checks` ADD COLUMN `counted_matter_ids` TEXT NULL AFTER `state`",
			{},
			arguments.schema.getDefaultOptions()
		);
	}

	function down( schema, qb ){
		queryExecute( "ALTER TABLE `closure_checks` DROP COLUMN `counted_matter_ids`", {}, arguments.schema.getDefaultOptions() );
	}

}
