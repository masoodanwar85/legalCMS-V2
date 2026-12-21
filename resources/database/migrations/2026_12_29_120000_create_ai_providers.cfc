/**
 * The AI services a firm has signed up to (G01, the first part): which
 * provider, the firm's own key for it, the model to ask, and whether it is
 * switched on. Enabled providers are tried in `priority` order, so one
 * provider being down does not stop the work.
 *
 * The key is stored sealed (AES-GCM, with AI_KEY_ENCRYPTION_KEY, which never
 * touches the database) in `secret_encrypted`. The column is named so the
 * firm export leaves it out, as it does two-step secrets; `key_hint` keeps
 * the last four characters so a person can tell which key is in use.
 */
component {

	function up( schema, qb ){
		queryExecute(
			"
			CREATE TABLE `ai_providers` (
				`id`                 BIGINT UNSIGNED  NOT NULL AUTO_INCREMENT,
				`firm_id`            BIGINT UNSIGNED  NOT NULL,
				`kind`               VARCHAR(30)      NOT NULL,
				`name`               VARCHAR(100)     NOT NULL,
				`is_enabled`         TINYINT(1)       NOT NULL DEFAULT 0,
				`model`              VARCHAR(150)     NULL,
				`base_url`           VARCHAR(255)     NULL,
				`priority`           INT UNSIGNED     NOT NULL DEFAULT 1,
				`secret_encrypted`   TEXT             NULL,
				`key_hint`           VARCHAR(8)       NULL,
				`last_checked_at`    DATETIME         NULL,
				`last_check_status`  VARCHAR(20)      NULL,
				`last_check_message` VARCHAR(255)     NULL,
				`version`            INT UNSIGNED     NOT NULL DEFAULT 1,
				`created_at`         DATETIME         NOT NULL,
				`updated_at`         DATETIME         NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_ai_providers_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_ai_providers_firm_name` (`firm_id`, `name`),
				KEY `idx_ai_providers_firm_order` (`firm_id`, `is_enabled`, `priority`),
				CONSTRAINT `ck_ai_providers_check_status` CHECK (`last_check_status` IS NULL OR `last_check_status` IN ('ok','failed')),
				CONSTRAINT `fk_ai_providers_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			arguments.schema.getDefaultOptions()
		);
	}

	function down( schema, qb ){
		queryExecute( "DROP TABLE IF EXISTS `ai_providers`", {}, arguments.schema.getDefaultOptions() );
	}

}
