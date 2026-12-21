/**
 * Two-step sign-in (A03.6): an authenticator app's code after the password.
 *
 * `user_two_step` and `user_recovery_codes` belong to a user, not a firm: the
 * platform super admin has no firm and needs two-step as much as anyone. They
 * carry no `firm_id` on purpose, which also keeps them out of a firm's data
 * export, where a secret has no place. They go with the user (CASCADE).
 *
 * `secret_encrypted` is the TOTP secret under AES-GCM with a key from the
 * environment, never in the database: a leaked dump alone cannot mint codes.
 * `enabled_at` is NULL while a secret is waiting for its first code.
 * `last_step` is the 30-second step of the last code accepted, so the same
 * code cannot be used twice inside its window.
 *
 * `auth_challenges` is the short-lived, single-use proof that the password
 * was right, handed back to collect the code (`two_step`) or to set two-step
 * up when the firm requires it (`setup`). Only its SHA-256 is stored, as for
 * API tokens. It is not a token: no endpoint but those two accepts it.
 */
component {

	function up( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		queryExecute(
			"
			CREATE TABLE `user_two_step` (
				`user_id`          BIGINT UNSIGNED NOT NULL,
				`secret_encrypted` VARCHAR(255)    NOT NULL,
				`enabled_at`       DATETIME        NULL,
				`last_step`        BIGINT UNSIGNED NULL,
				`created_at`       DATETIME        NOT NULL,
				`updated_at`       DATETIME        NOT NULL,
				PRIMARY KEY (`user_id`),
				CONSTRAINT `fk_user_two_step_user`
					FOREIGN KEY (`user_id`) REFERENCES `users` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		queryExecute(
			"
			CREATE TABLE `user_recovery_codes` (
				`id`         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`user_id`    BIGINT UNSIGNED NOT NULL,
				`code_hash`  CHAR(64)        NOT NULL,
				`used_at`    DATETIME        NULL,
				`created_at` DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_user_recovery_codes` (`user_id`, `code_hash`),
				CONSTRAINT `fk_user_recovery_codes_user`
					FOREIGN KEY (`user_id`) REFERENCES `users` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		queryExecute(
			"
			CREATE TABLE `auth_challenges` (
				`id`         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`    BIGINT UNSIGNED NOT NULL,
				`user_id`    BIGINT UNSIGNED NOT NULL,
				`purpose`    VARCHAR(20)     NOT NULL,
				`token_hash` CHAR(64)        NOT NULL,
				`attempts`   INT UNSIGNED    NOT NULL DEFAULT 0,
				`expires_at` DATETIME        NOT NULL,
				`used_at`    DATETIME        NULL,
				`created_at` DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_auth_challenges_hash` (`token_hash`),
				KEY `idx_auth_challenges_firm` (`firm_id`, `expires_at`),
				KEY `idx_auth_challenges_user` (`user_id`),
				CONSTRAINT `ck_auth_challenges_purpose` CHECK (`purpose` IN ('two_step','setup')),
				CONSTRAINT `fk_auth_challenges_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_auth_challenges_user`
					FOREIGN KEY (`user_id`) REFERENCES `users` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);
	}

	function down( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		queryExecute( "DROP TABLE IF EXISTS `auth_challenges`", {}, options );
		queryExecute( "DROP TABLE IF EXISTS `user_recovery_codes`", {}, options );
		queryExecute( "DROP TABLE IF EXISTS `user_two_step`", {}, options );
	}

}
