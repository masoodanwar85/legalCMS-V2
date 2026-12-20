/**
 * Retention periods, legal holds and signed engagement letters (plan modules
 * D04 and B03).
 *
 *   retention_rules        how long the firm keeps a closed file, for every
 *                          matter or for one matter type, and where that
 *                          period comes from (no `years`: kept permanently)
 *   legal_holds            why a matter's records must not be removed, and its release
 *   engagement_documents   the exact document version showing a client's acceptance
 *
 * No period is seeded. How long a file must be kept has not been verified for
 * this product, so the firm enters its own.
 *
 * A hold is on one matter, not a list of them: a hold over a hidden matter
 * would otherwise have to be hidden from people working on the visible one.
 *
 * Requires MySQL 8.0.16+ (enforced CHECK, functional key).
 */
component {

	function up( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		for ( var sql in [
			// One rule per matter type and one for the rest: NULLs alone would not collide.
			"
			CREATE TABLE `retention_rules` (
				`id`             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`        BIGINT UNSIGNED NOT NULL,
				`matter_type_id` BIGINT UNSIGNED NULL,
				`years`          INT UNSIGNED    NULL,
				`source`         VARCHAR(500)    NOT NULL,
				`version`        INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`     DATETIME        NOT NULL,
				`updated_at`     DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_retention_rules_matter_type_id` ( `firm_id`, ( COALESCE(`matter_type_id`, 0) ) ),
				KEY `ix_retention_rules_type` (`matter_type_id`, `firm_id`),
				CONSTRAINT `ck_retention_rules_years` CHECK (`years` IS NULL OR `years` BETWEEN 1 AND 100),
				CONSTRAINT `fk_retention_rules_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_retention_rules_type`
					FOREIGN KEY (`matter_type_id`, `firm_id`) REFERENCES `matter_types` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `legal_holds` (
				`id`                  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`             BIGINT UNSIGNED NOT NULL,
				`matter_id`           BIGINT UNSIGNED NOT NULL,
				`reason`              VARCHAR(1000)   NOT NULL,
				`placed_by_user_id`   BIGINT UNSIGNED NULL,
				`placed_by_name`      VARCHAR(150)    NOT NULL,
				`released_at`         DATETIME        NULL,
				`released_by_user_id` BIGINT UNSIGNED NULL,
				`released_by_name`    VARCHAR(150)    NULL,
				`release_reason`      VARCHAR(1000)   NULL,
				`version`             INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`          DATETIME        NOT NULL,
				`updated_at`          DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				KEY `ix_legal_holds_matter` (`matter_id`, `firm_id`, `released_at`),
				CONSTRAINT `ck_legal_holds_released` CHECK (
					`released_at` IS NULL OR ( `released_by_name` IS NOT NULL AND `release_reason` IS NOT NULL )
				),
				CONSTRAINT `fk_legal_holds_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_legal_holds_placed_by`
					FOREIGN KEY (`placed_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_legal_holds_released_by`
					FOREIGN KEY (`released_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"ALTER TABLE `engagement_acceptances` ADD UNIQUE KEY `uq_engagement_acceptances_id_firm` (`id`, `firm_id`)",
			"
			CREATE TABLE `engagement_documents` (
				`id`                  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`             BIGINT UNSIGNED NOT NULL,
				`acceptance_id`       BIGINT UNSIGNED NOT NULL,
				`document_version_id` BIGINT UNSIGNED NOT NULL,
				`attached_by_user_id` BIGINT UNSIGNED NULL,
				`attached_by_name`    VARCHAR(150)    NOT NULL,
				`version`             INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`          DATETIME        NOT NULL,
				`updated_at`          DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_engagement_documents_pair` (`acceptance_id`, `document_version_id`),
				KEY `ix_engagement_documents_acceptance` (`acceptance_id`, `firm_id`),
				KEY `ix_engagement_documents_version` (`document_version_id`, `firm_id`),
				CONSTRAINT `fk_engagement_documents_acceptance`
					FOREIGN KEY (`acceptance_id`, `firm_id`) REFERENCES `engagement_acceptances` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_engagement_documents_version`
					FOREIGN KEY (`document_version_id`, `firm_id`) REFERENCES `document_versions` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_engagement_documents_attached_by`
					FOREIGN KEY (`attached_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			"
		] ) {
			queryExecute( sql, {}, options );
		}
	}

	function down( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		for ( var sql in [
			"DROP TABLE IF EXISTS `engagement_documents`",
			"ALTER TABLE `engagement_acceptances` DROP KEY `uq_engagement_acceptances_id_firm`",
			"DROP TABLE IF EXISTS `legal_holds`",
			"DROP TABLE IF EXISTS `retention_rules`"
		] ) {
			queryExecute( sql, {}, options );
		}
	}

}
