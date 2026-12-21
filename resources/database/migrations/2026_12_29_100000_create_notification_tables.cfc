/**
 * Reminder emails (A07, first part): task and deadline reminders are sent by
 * email as well as shown on screen.
 *
 *   notification_preferences  one row per person who changed a setting; no
 *                             row means the defaults (email reminders on)
 *   notification_deliveries   one row per reminder per person per channel,
 *                             unique on its key, so a reminder is sent once
 *                             however often the run repeats or how many
 *                             servers run it
 *
 * `dedupe_key` names the reminder and the date it is for (for example
 * `task:12:2026-12-21`), so a task given a new reminder date, or a deadline
 * moved, reminds again; the same one never does.
 *
 * The in-app inbox (`notifications`) is not built yet: reminders already show
 * on screen in Tasks and Deadlines.
 */
component {

	function up( schema, qb ){
		queryExecute(
			"
			CREATE TABLE `notification_preferences` (
				`id`              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`         BIGINT UNSIGNED NOT NULL,
				`user_id`         BIGINT UNSIGNED NOT NULL,
				`email_reminders` TINYINT(1)      NOT NULL DEFAULT 1,
				`created_at`      DATETIME        NOT NULL,
				`updated_at`      DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_notification_preferences_user` (`firm_id`, `user_id`),
				CONSTRAINT `fk_notification_preferences_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_notification_preferences_user`
					FOREIGN KEY (`user_id`, `firm_id`) REFERENCES `users` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			arguments.schema.getDefaultOptions()
		);

		queryExecute(
			"
			CREATE TABLE `notification_deliveries` (
				`id`           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`      BIGINT UNSIGNED NOT NULL,
				`user_id`      BIGINT UNSIGNED NOT NULL,
				`channel`      VARCHAR(20)     NOT NULL,
				`dedupe_key`   VARCHAR(150)    NOT NULL,
				`source`       VARCHAR(40)     NOT NULL,
				`status`       VARCHAR(20)     NOT NULL DEFAULT 'pending',
				`attempts`     INT UNSIGNED    NOT NULL DEFAULT 0,
				`last_error`   VARCHAR(500)    NULL,
				`claimed_at`   DATETIME        NULL,
				`sent_at`      DATETIME        NULL,
				`created_at`   DATETIME        NOT NULL,
				`updated_at`   DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_notification_deliveries_key` (`firm_id`, `user_id`, `channel`, `dedupe_key`),
				KEY `idx_notification_deliveries_status` (`firm_id`, `status`),
				CONSTRAINT `ck_notification_deliveries_channel` CHECK (`channel` IN ('email')),
				CONSTRAINT `ck_notification_deliveries_status` CHECK (`status` IN ('pending', 'sending', 'sent', 'failed')),
				CONSTRAINT `fk_notification_deliveries_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_notification_deliveries_user`
					FOREIGN KEY (`user_id`, `firm_id`) REFERENCES `users` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			arguments.schema.getDefaultOptions()
		);
	}

	function down( schema, qb ){
		queryExecute( "DROP TABLE IF EXISTS `notification_deliveries`", {}, arguments.schema.getDefaultOptions() );
		queryExecute( "DROP TABLE IF EXISTS `notification_preferences`", {}, arguments.schema.getDefaultOptions() );
	}

}
