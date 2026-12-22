/**
 * Merging duplicate contacts (A04.8).
 *
 *   contact_merges  one row per duplicate folded into another contact: what it
 *                   was called and its client number, if its client record went
 *                   too, so an old letter quoting that number still leads to
 *                   the person
 *
 * `gone_contact_id` has no foreign key: the contact it names no longer exists.
 */
component {

	function up( schema, qb ){
		queryExecute(
			"
			CREATE TABLE `contact_merges` (
				`id`                 BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`            BIGINT UNSIGNED NOT NULL,
				`kept_contact_id`    BIGINT UNSIGNED NOT NULL,
				`gone_contact_id`    BIGINT UNSIGNED NOT NULL,
				`gone_name`          VARCHAR(300)    NOT NULL,
				`gone_client_number` VARCHAR(40)     NULL,
				`merged_by_user_id`  BIGINT UNSIGNED NULL,
				`merged_by_name`     VARCHAR(150)    NOT NULL,
				`created_at`         DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				KEY `idx_contact_merges_kept` (`kept_contact_id`, `firm_id`),
				KEY `idx_contact_merges_number` (`firm_id`, `gone_client_number`),
				CONSTRAINT `fk_contact_merges_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_contact_merges_kept`
					FOREIGN KEY (`kept_contact_id`, `firm_id`) REFERENCES `contacts` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_contact_merges_user`
					FOREIGN KEY (`merged_by_user_id`) REFERENCES `users` (`id`)
					ON DELETE SET NULL ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			arguments.schema.getDefaultOptions()
		);
	}

	function down( schema, qb ){
		queryExecute( "DROP TABLE IF EXISTS `contact_merges`", {}, arguments.schema.getDefaultOptions() );
	}

}
