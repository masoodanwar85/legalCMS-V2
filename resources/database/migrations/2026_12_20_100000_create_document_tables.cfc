/**
 * Documents (plan modules B08 Document Management and B09 Document Automation).
 *
 *   stored_files            a file's bytes as we hold them: a private storage key we
 *                           chose, its SHA-256, size, type and malware scan result
 *   documents               a document of a matter: its title, kind and status
 *   document_versions       every version of a document, numbered, never changed;
 *                           an approval is of one exact version and its hash
 *   document_version_files  the files of a version: the original, and a PDF rendition
 *   document_templates      a precedent the firm generates documents from
 *   template_versions       its text, drafted then approved; an approved version is frozen
 *   clauses                 reusable wording a template pulls in by its key
 *   clause_versions         a clause's text, drafted then approved, frozen once approved
 *   generation_runs         what one generation used: the template version, the clause
 *                           versions and every merged value, so it can be run again
 *
 * **A version is never edited.** A new upload, a generation or a restore adds
 * the next version; restoring an old one copies it forward as a new version.
 * The only change to a version row is its approval, made once.
 *
 * **Approval is of exact bytes.** It records the version and the SHA-256 of
 * its original file. A later version is not approved by it.
 *
 * **Files are private.** Nothing is stored under the webroot or under a name
 * the uploader chose; a file is only ever read back through the API after the
 * firm, the matter's walls and the permission are checked.
 *
 * Child rows use composite `(x_id, firm_id)` CASCADE keys, so a row can never
 * point into another firm. Who did something is a single-column SET NULL key
 * to `users`, with the name kept beside it so the record survives the user.
 * A version's `restored_from_version_id` and a document's
 * `related_document_id` are checked by the service, in the same firm.
 *
 * Requires MySQL 8.0.16+ (enforced CHECK).
 */
component {

	function up( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		for ( var sql in [
			"
			CREATE TABLE `stored_files` (
				`id`           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`      BIGINT UNSIGNED NOT NULL,
				`storage_key`  VARCHAR(255)    NOT NULL,
				`sha256`       CHAR(64)        NOT NULL,
				`size_bytes`   BIGINT UNSIGNED NOT NULL,
				`mime_type`    VARCHAR(120)    NOT NULL,
				`extension`    VARCHAR(10)     NOT NULL,
				`scan_status`  VARCHAR(20)     NOT NULL DEFAULT 'pending',
				`scan_detail`  VARCHAR(255)    NULL,
				`scanned_at`   DATETIME        NULL,
				`version`      INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`   DATETIME        NOT NULL,
				`updated_at`   DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_stored_files_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_stored_files_key` (`storage_key`),
				KEY `ix_stored_files_firm_hash` (`firm_id`, `sha256`),
				CONSTRAINT `ck_stored_files_scan` CHECK (`scan_status` IN ('pending', 'clean', 'infected', 'not_scanned', 'failed')),
				CONSTRAINT `fk_stored_files_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `documents` (
				`id`                     BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`                BIGINT UNSIGNED NOT NULL,
				`matter_id`              BIGINT UNSIGNED NOT NULL,
				`title`                  VARCHAR(255)    NOT NULL,
				`kind`                   VARCHAR(20)     NOT NULL DEFAULT 'draft',
				`category`               VARCHAR(100)    NULL,
				`status`                 VARCHAR(20)     NOT NULL DEFAULT 'active',
				`related_document_id`    BIGINT UNSIGNED NULL,
				`latest_version_number`  INT UNSIGNED    NOT NULL DEFAULT 0,
				`description`            VARCHAR(1000)   NULL,
				`created_by_user_id`     BIGINT UNSIGNED NULL,
				`created_by_name`        VARCHAR(150)    NULL,
				`version`                INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`             DATETIME        NOT NULL,
				`updated_at`             DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_documents_id_firm` (`id`, `firm_id`),
				KEY `ix_documents_matter` (`matter_id`, `firm_id`),
				KEY `ix_documents_firm_status` (`firm_id`, `status`),
				CONSTRAINT `ck_documents_kind` CHECK (`kind` IN ('draft', 'executed', 'received', 'correspondence', 'evidence', 'other')),
				CONSTRAINT `ck_documents_status` CHECK (`status` IN ('active', 'final', 'archived')),
				CONSTRAINT `fk_documents_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_documents_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_documents_created_by`
					FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `document_versions` (
				`id`                        BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`                   BIGINT UNSIGNED NOT NULL,
				`document_id`               BIGINT UNSIGNED NOT NULL,
				`version_number`            INT UNSIGNED    NOT NULL,
				`source`                    VARCHAR(20)     NOT NULL,
				`restored_from_version_id`  BIGINT UNSIGNED NULL,
				`note`                      VARCHAR(1000)   NULL,
				`sha256`                    CHAR(64)        NOT NULL,
				`created_by_user_id`        BIGINT UNSIGNED NULL,
				`created_by_name`           VARCHAR(150)    NULL,
				`approved_at`               DATETIME        NULL,
				`approved_by_user_id`       BIGINT UNSIGNED NULL,
				`approved_by_name`          VARCHAR(150)    NULL,
				`approved_sha256`           CHAR(64)        NULL,
				`approval_note`             VARCHAR(1000)   NULL,
				`version`                   INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`                DATETIME        NOT NULL,
				`updated_at`                DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_document_versions_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_document_versions_number` (`firm_id`, `document_id`, `version_number`),
				KEY `ix_document_versions_document` (`document_id`, `firm_id`),
				CONSTRAINT `ck_document_versions_source` CHECK (`source` IN ('upload', 'generated', 'restored')),
				CONSTRAINT `fk_document_versions_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_document_versions_document`
					FOREIGN KEY (`document_id`, `firm_id`) REFERENCES `documents` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_document_versions_created_by`
					FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_document_versions_approved_by`
					FOREIGN KEY (`approved_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `document_version_files` (
				`id`                   BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`              BIGINT UNSIGNED NOT NULL,
				`document_version_id`  BIGINT UNSIGNED NOT NULL,
				`stored_file_id`       BIGINT UNSIGNED NOT NULL,
				`role`                 VARCHAR(20)     NOT NULL DEFAULT 'original',
				`original_name`        VARCHAR(255)    NOT NULL,
				`version`              INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`           DATETIME        NOT NULL,
				`updated_at`           DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_document_version_files_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_document_version_files_role` (`firm_id`, `document_version_id`, `role`),
				KEY `ix_document_version_files_version` (`document_version_id`, `firm_id`),
				KEY `ix_document_version_files_file` (`stored_file_id`, `firm_id`),
				CONSTRAINT `ck_document_version_files_role` CHECK (`role` IN ('original', 'pdf')),
				CONSTRAINT `fk_document_version_files_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_document_version_files_version`
					FOREIGN KEY (`document_version_id`, `firm_id`) REFERENCES `document_versions` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_document_version_files_file`
					FOREIGN KEY (`stored_file_id`, `firm_id`) REFERENCES `stored_files` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `document_templates` (
				`id`                     BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`                BIGINT UNSIGNED NOT NULL,
				`name`                   VARCHAR(150)    NOT NULL,
				`category`               VARCHAR(100)    NULL,
				`description`            VARCHAR(1000)   NULL,
				`document_kind`          VARCHAR(20)     NOT NULL DEFAULT 'draft',
				`is_active`              TINYINT(1)      NOT NULL DEFAULT 1,
				`latest_version_number`  INT UNSIGNED    NOT NULL DEFAULT 0,
				`version`                INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`             DATETIME        NOT NULL,
				`updated_at`             DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_document_templates_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_document_templates_name` (`firm_id`, `name`),
				CONSTRAINT `ck_document_templates_kind` CHECK (`document_kind` IN ('draft', 'executed', 'received', 'correspondence', 'evidence', 'other')),
				CONSTRAINT `fk_document_templates_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `template_versions` (
				`id`                   BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`              BIGINT UNSIGNED NOT NULL,
				`template_id`          BIGINT UNSIGNED NOT NULL,
				`version_number`       INT UNSIGNED    NOT NULL,
				`status`               VARCHAR(20)     NOT NULL DEFAULT 'draft',
				`body`                 MEDIUMTEXT      NOT NULL,
				`body_sha256`          CHAR(64)        NOT NULL,
				`change_note`          VARCHAR(1000)   NULL,
				`created_by_user_id`   BIGINT UNSIGNED NULL,
				`created_by_name`      VARCHAR(150)    NULL,
				`approved_at`          DATETIME        NULL,
				`approved_by_user_id`  BIGINT UNSIGNED NULL,
				`approved_by_name`     VARCHAR(150)    NULL,
				`version`              INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`           DATETIME        NOT NULL,
				`updated_at`           DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_template_versions_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_template_versions_number` (`firm_id`, `template_id`, `version_number`),
				KEY `ix_template_versions_template` (`template_id`, `firm_id`),
				CONSTRAINT `ck_template_versions_status` CHECK (`status` IN ('draft', 'approved', 'retired')),
				CONSTRAINT `fk_template_versions_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_template_versions_template`
					FOREIGN KEY (`template_id`, `firm_id`) REFERENCES `document_templates` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_template_versions_created_by`
					FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_template_versions_approved_by`
					FOREIGN KEY (`approved_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `clauses` (
				`id`                     BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`                BIGINT UNSIGNED NOT NULL,
				`clause_key`             VARCHAR(60)     NOT NULL,
				`name`                   VARCHAR(150)    NOT NULL,
				`category`               VARCHAR(100)    NULL,
				`is_active`              TINYINT(1)      NOT NULL DEFAULT 1,
				`latest_version_number`  INT UNSIGNED    NOT NULL DEFAULT 0,
				`version`                INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`             DATETIME        NOT NULL,
				`updated_at`             DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_clauses_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_clauses_key` (`firm_id`, `clause_key`),
				CONSTRAINT `fk_clauses_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `clause_versions` (
				`id`                   BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`              BIGINT UNSIGNED NOT NULL,
				`clause_id`            BIGINT UNSIGNED NOT NULL,
				`version_number`       INT UNSIGNED    NOT NULL,
				`status`               VARCHAR(20)     NOT NULL DEFAULT 'draft',
				`body`                 MEDIUMTEXT      NOT NULL,
				`body_sha256`          CHAR(64)        NOT NULL,
				`change_note`          VARCHAR(1000)   NULL,
				`created_by_user_id`   BIGINT UNSIGNED NULL,
				`created_by_name`      VARCHAR(150)    NULL,
				`approved_at`          DATETIME        NULL,
				`approved_by_user_id`  BIGINT UNSIGNED NULL,
				`approved_by_name`     VARCHAR(150)    NULL,
				`version`              INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`           DATETIME        NOT NULL,
				`updated_at`           DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_clause_versions_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_clause_versions_number` (`firm_id`, `clause_id`, `version_number`),
				KEY `ix_clause_versions_clause` (`clause_id`, `firm_id`),
				CONSTRAINT `ck_clause_versions_status` CHECK (`status` IN ('draft', 'approved', 'retired')),
				CONSTRAINT `fk_clause_versions_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_clause_versions_clause`
					FOREIGN KEY (`clause_id`, `firm_id`) REFERENCES `clauses` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_clause_versions_created_by`
					FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_clause_versions_approved_by`
					FOREIGN KEY (`approved_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `generation_runs` (
				`id`                    BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`               BIGINT UNSIGNED NOT NULL,
				`template_version_id`   BIGINT UNSIGNED NOT NULL,
				`matter_id`             BIGINT UNSIGNED NOT NULL,
				`document_version_id`   BIGINT UNSIGNED NOT NULL,
				`repeat_of_run_id`      BIGINT UNSIGNED NULL,
				`snapshot`              MEDIUMTEXT      NOT NULL,
				`snapshot_sha256`       CHAR(64)        NOT NULL,
				`output_sha256`         CHAR(64)        NOT NULL,
				`created_by_user_id`    BIGINT UNSIGNED NULL,
				`created_by_name`       VARCHAR(150)    NULL,
				`version`               INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`            DATETIME        NOT NULL,
				`updated_at`            DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_generation_runs_id_firm` (`id`, `firm_id`),
				KEY `ix_generation_runs_matter` (`matter_id`, `firm_id`),
				KEY `ix_generation_runs_template_version` (`template_version_id`, `firm_id`),
				KEY `ix_generation_runs_document_version` (`document_version_id`, `firm_id`),
				CONSTRAINT `fk_generation_runs_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_generation_runs_template_version`
					FOREIGN KEY (`template_version_id`, `firm_id`) REFERENCES `template_versions` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_generation_runs_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_generation_runs_document_version`
					FOREIGN KEY (`document_version_id`, `firm_id`) REFERENCES `document_versions` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_generation_runs_created_by`
					FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			"
		] ) {
			queryExecute( sql, {}, options );
		}
	}

	function down( schema, qb ){
		for ( var table in [
			"generation_runs",
			"clause_versions",
			"clauses",
			"template_versions",
			"document_templates",
			"document_version_files",
			"document_versions",
			"documents",
			"stored_files"
		] ) {
			queryExecute( "DROP TABLE IF EXISTS `#table#`", {}, arguments.schema.getDefaultOptions() );
		}
	}

}
