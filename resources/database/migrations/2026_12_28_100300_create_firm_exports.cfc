/**
 * A firm's own copy of all its data, as a ZIP it downloads.
 *
 * The row is the record of who exported when, and is kept after the file is
 * deleted (`expired`). The file itself lives in private storage under a
 * random name and is removed once `expires_at` passes.
 */
component {

	function up( schema, qb ){
		queryExecute(
			"
			CREATE TABLE `firm_exports` (
				`id`            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`       BIGINT UNSIGNED NOT NULL,
				`requested_by`  BIGINT UNSIGNED NOT NULL,
				`status`        VARCHAR(20)     NOT NULL DEFAULT 'pending',
				`storage_key`   VARCHAR(255)    NULL,
				`size_bytes`    BIGINT UNSIGNED NULL,
				`summary`       TEXT            NULL,
				`error`         VARCHAR(255)    NULL,
				`completed_at`  DATETIME        NULL,
				`expires_at`    DATETIME        NULL,
				`created_at`    DATETIME        NOT NULL,
				`updated_at`    DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				KEY `idx_firm_exports_firm` (`firm_id`, `created_at`),
				KEY `idx_firm_exports_expiry` (`status`, `expires_at`),
				CONSTRAINT `ck_firm_exports_status` CHECK (`status` IN ('pending','running','ready','failed','expired')),
				CONSTRAINT `fk_firm_exports_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_firm_exports_user`
					FOREIGN KEY (`requested_by`, `firm_id`) REFERENCES `users` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			arguments.schema.getDefaultOptions()
		);
	}

	function down( schema, qb ){
		queryExecute( "DROP TABLE IF EXISTS `firm_exports`", {}, arguments.schema.getDefaultOptions() );
	}

}
