/**
 * "Forgot password" (A03.8): a single-use link that works for an hour.
 *
 * Only the SHA-256 of the link's token is stored, as for API tokens, so a
 * leaked table cannot be used to reset anyone's password. Bound to the firm
 * the request came in on: a link from firm A's address does nothing on
 * firm B's.
 */
component {

	function up( schema, qb ){
		queryExecute(
			"
			CREATE TABLE `password_resets` (
				`id`         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`    BIGINT UNSIGNED NOT NULL,
				`user_id`    BIGINT UNSIGNED NOT NULL,
				`token_hash` CHAR(64)        NOT NULL,
				`expires_at` DATETIME        NOT NULL,
				`used_at`    DATETIME        NULL,
				`created_at` DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_password_resets_hash` (`token_hash`),
				KEY `idx_password_resets_firm_user` (`firm_id`, `user_id`, `created_at`),
				CONSTRAINT `fk_password_resets_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_password_resets_user`
					FOREIGN KEY (`user_id`) REFERENCES `users` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			arguments.schema.getDefaultOptions()
		);
	}

	function down( schema, qb ){
		queryExecute( "DROP TABLE IF EXISTS `password_resets`", {}, arguments.schema.getDefaultOptions() );
	}

}
