/**
 * Who recorded an identity check, as a user and not only a name, so its
 * review reminder has someone to go to (A04.9).
 *
 * NULL for checks recorded before this: their name was kept but not which
 * login it was, and two people can share a name. Their reminders go to the
 * firm's owners. Single-column and SET NULL, as every optional user reference
 * is: the check outlives the login.
 */
component {

	function up( schema, qb ){
		queryExecute(
			"ALTER TABLE `contact_verifications`
			   ADD COLUMN `recorded_by_user_id` BIGINT UNSIGNED NULL AFTER `verified_by_name`,
			   ADD KEY `ix_contact_verifications_review` (`firm_id`, `review_on`),
			   ADD CONSTRAINT `fk_contact_verifications_recorded_by`
			       FOREIGN KEY (`recorded_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL",
			{},
			arguments.schema.getDefaultOptions()
		);
	}

	function down( schema, qb ){
		queryExecute(
			"ALTER TABLE `contact_verifications`
			   DROP FOREIGN KEY `fk_contact_verifications_recorded_by`,
			   DROP KEY `ix_contact_verifications_review`,
			   DROP COLUMN `recorded_by_user_id`",
			{},
			arguments.schema.getDefaultOptions()
		);
	}

}
