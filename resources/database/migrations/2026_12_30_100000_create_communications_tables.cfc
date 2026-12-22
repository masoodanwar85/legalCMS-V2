/**
 * Communications (plan module B10): what was said to and by the client and
 * others on a matter.
 *
 *   communications              an email, a phone call or a file note
 *   communication_participants  who it was from, to, copied to, on the call or
 *                               present: names and addresses as they were then
 *   communication_files         the email as it was received, its attachments, and
 *                               files added by hand
 *
 * **An entry is never edited or deleted.** A mistake in one typed by hand is
 * corrected by a new entry that names the old one. One put on the wrong
 * matter is withdrawn: the row stays, with who withdrew it and why.
 *
 * `message_key` is a hash of the email's own Message-ID, unique on a matter,
 * so the same email is not saved twice there. A withdrawn entry gives it up,
 * so the email can be saved again if withdrawing it was the mistake.
 *
 * A `communication_files` row with no `stored_file_id` names an attachment
 * that was not kept separately, and why. It is still inside the original.
 *
 * `occurred_at` is UTC. Requires MySQL 8.0.16+ (enforced CHECK).
 */
component {

	function up( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		for ( var sql in [
			"
			CREATE TABLE `communications` (
				`id`                         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`                    BIGINT UNSIGNED NOT NULL,
				`matter_id`                  BIGINT UNSIGNED NOT NULL,
				`kind`                       VARCHAR(20)     NOT NULL,
				`source`                     VARCHAR(20)     NOT NULL,
				`direction`                  VARCHAR(20)     NULL,
				`occurred_at`                DATETIME        NOT NULL,
				`subject`                    VARCHAR(500)    NOT NULL,
				`body`                       MEDIUMTEXT      NULL,
				`duration_minutes`           INT UNSIGNED    NULL,
				`message_id`                 VARCHAR(500)    NULL,
				`message_key`                CHAR(64)        NULL,
				`corrects_communication_id`  BIGINT UNSIGNED NULL,
				`recorded_by_user_id`        BIGINT UNSIGNED NULL,
				`recorded_by_name`           VARCHAR(150)    NOT NULL,
				`withdrawn_at`               DATETIME        NULL,
				`withdrawn_by_user_id`       BIGINT UNSIGNED NULL,
				`withdrawn_by_name`          VARCHAR(150)    NULL,
				`withdrawn_reason`           VARCHAR(1000)   NULL,
				`version`                    INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`                 DATETIME        NOT NULL,
				`updated_at`                 DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_communications_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_communications_message_key` (`firm_id`, `matter_id`, `message_key`),
				KEY `ix_communications_corrects` (`corrects_communication_id`),
				KEY `ix_communications_matter` (`matter_id`, `firm_id`, `occurred_at`),
				CONSTRAINT `ck_communications_kind` CHECK (`kind` IN ('email', 'call', 'file_note')),
				CONSTRAINT `ck_communications_source` CHECK (`source` IN ('typed', 'imported')),
				CONSTRAINT `ck_communications_direction` CHECK (`direction` IN ('incoming', 'outgoing')),
				CONSTRAINT `fk_communications_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_communications_corrects`
					FOREIGN KEY (`corrects_communication_id`) REFERENCES `communications` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_communications_recorded_by`
					FOREIGN KEY (`recorded_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_communications_withdrawn_by`
					FOREIGN KEY (`withdrawn_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `communication_participants` (
				`id`                BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`           BIGINT UNSIGNED NOT NULL,
				`communication_id`  BIGINT UNSIGNED NOT NULL,
				`role`              VARCHAR(20)     NOT NULL,
				`name`              VARCHAR(255)    NULL,
				`address`           VARCHAR(255)    NULL,
				`contact_id`        BIGINT UNSIGNED NULL,
				`version`           INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`        DATETIME        NOT NULL,
				`updated_at`        DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_communication_participants_id_firm` (`id`, `firm_id`),
				KEY `ix_communication_participants_communication` (`communication_id`, `firm_id`),
				CONSTRAINT `ck_communication_participants_role` CHECK (`role` IN ('from', 'to', 'cc', 'bcc', 'spoke_with', 'present')),
				CONSTRAINT `fk_communication_participants_communication`
					FOREIGN KEY (`communication_id`, `firm_id`) REFERENCES `communications` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_communication_participants_contact`
					FOREIGN KEY (`contact_id`) REFERENCES `contacts` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `communication_files` (
				`id`                BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`           BIGINT UNSIGNED NOT NULL,
				`communication_id`  BIGINT UNSIGNED NOT NULL,
				`stored_file_id`    BIGINT UNSIGNED NULL,
				`role`              VARCHAR(20)     NOT NULL,
				`original_name`     VARCHAR(255)    NOT NULL,
				`not_kept_reason`   VARCHAR(255)    NULL,
				`document_id`       BIGINT UNSIGNED NULL,
				`added_by_user_id`  BIGINT UNSIGNED NULL,
				`added_by_name`     VARCHAR(150)    NOT NULL,
				`version`           INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`        DATETIME        NOT NULL,
				`updated_at`        DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_communication_files_id_firm` (`id`, `firm_id`),
				KEY `ix_communication_files_communication` (`communication_id`, `firm_id`),
				KEY `ix_communication_files_stored_file` (`stored_file_id`, `firm_id`),
				CONSTRAINT `ck_communication_files_role` CHECK (`role` IN ('original', 'attachment', 'added')),
				CONSTRAINT `fk_communication_files_communication`
					FOREIGN KEY (`communication_id`, `firm_id`) REFERENCES `communications` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_communication_files_stored_file`
					FOREIGN KEY (`stored_file_id`, `firm_id`) REFERENCES `stored_files` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_communication_files_document`
					FOREIGN KEY (`document_id`) REFERENCES `documents` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_communication_files_added_by`
					FOREIGN KEY (`added_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			"
		] ) {
			queryExecute( sql, {}, options );
		}
	}

	function down( schema, qb ){
		for ( var table in [ "communication_files", "communication_participants", "communications" ] ) {
			queryExecute( "DROP TABLE IF EXISTS `#table#`", {}, arguments.schema.getDefaultOptions() );
		}
	}

}
