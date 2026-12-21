/**
 * Sign out when idle (A03.7) applies to a person's sign-in, not to an
 * integration token, so a token has to say which it is. Until now the only
 * difference was the name "Web sign-in", which is not something to make a
 * security rule hang on.
 */
component {

	function up( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		queryExecute(
			"ALTER TABLE `api_tokens` ADD COLUMN `is_sign_in` TINYINT(1) NOT NULL DEFAULT 0 AFTER `prefix`",
			{},
			options
		);

		// Sessions already open when this runs.
		queryExecute(
			"UPDATE `api_tokens` SET `is_sign_in` = 1 WHERE `name` = 'Web sign-in'",
			{},
			options
		);
	}

	function down( schema, qb ){
		queryExecute( "ALTER TABLE `api_tokens` DROP COLUMN `is_sign_in`", {}, arguments.schema.getDefaultOptions() );
	}

}
