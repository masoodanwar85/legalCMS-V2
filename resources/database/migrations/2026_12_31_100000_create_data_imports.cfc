/**
 * Importing a firm's existing records (contacts, clients and open matters).
 *
 *   data_imports          one uploaded spreadsheet: the rows as read, what was
 *                         decided about them, and what became of it
 *   data_import_records   each contact, client and matter an import made, so it
 *                         can be undone
 *   matters.origin        `enquiry`, or `import` for a matter with no conflict
 *                         check recorded here
 *
 * `rows_json` holds the firm's own client list only while it is being
 * decided on: it is emptied when the import is done.
 *
 * `run_key` names one run. A run finds it changed when another has taken over.
 *
 * `baseline_json` is how many rows in each table pointed at the imported
 * records when the import finished. Undo compares: more means they are in use.
 *
 * `record_id` has no foreign key: it points at one of three tables, and
 * the row must outlive what it names after an undo.
 *
 * Requires MySQL 8.0.16+ (enforced CHECK).
 */
component {

	function up( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		for ( var sql in [
			"
			CREATE TABLE `data_imports` (
				`id`                  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`             BIGINT UNSIGNED NOT NULL,
				`status`              VARCHAR(20)     NOT NULL DEFAULT 'preview',
				`original_name`       VARCHAR(255)    NOT NULL,
				`rows_json`           LONGTEXT        NULL,
				`decisions_json`      LONGTEXT        NULL,
				`counts_json`         TEXT            NULL,
				`baseline_json`       TEXT            NULL,
				`error`               VARCHAR(500)    NULL,
				`run_key`             CHAR(36)        NULL,
				`confirmed_acting`    TINYINT(1)      NOT NULL DEFAULT 0,
				`created_by_user_id`  BIGINT UNSIGNED NULL,
				`created_by_name`     VARCHAR(150)    NOT NULL,
				`imported_at`         DATETIME        NULL,
				`undone_at`           DATETIME        NULL,
				`undone_by_user_id`   BIGINT UNSIGNED NULL,
				`undone_by_name`      VARCHAR(150)    NULL,
				`version`             INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`          DATETIME        NOT NULL,
				`updated_at`          DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_data_imports_id_firm` (`id`, `firm_id`),
				KEY `ix_data_imports_firm_status` (`firm_id`, `status`),
				CONSTRAINT `ck_data_imports_status` CHECK (`status` IN ('preview', 'running', 'imported', 'undone')),
				CONSTRAINT `fk_data_imports_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_data_imports_created_by`
					FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_data_imports_undone_by`
					FOREIGN KEY (`undone_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `data_import_records` (
				`id`              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`         BIGINT UNSIGNED NOT NULL,
				`import_id`       BIGINT UNSIGNED NOT NULL,
				`record_type`     VARCHAR(20)     NOT NULL,
				`record_id`       BIGINT UNSIGNED NOT NULL,
				`record_version`  INT UNSIGNED    NOT NULL,
				`source_row`      INT UNSIGNED    NOT NULL,
				`created_at`      DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_data_import_records_record` (`import_id`, `record_type`, `record_id`),
				KEY `ix_data_import_records_import` (`import_id`, `firm_id`),
				CONSTRAINT `ck_data_import_records_type` CHECK (`record_type` IN ('contact', 'client', 'matter')),
				CONSTRAINT `fk_data_import_records_import`
					FOREIGN KEY (`import_id`, `firm_id`) REFERENCES `data_imports` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			ALTER TABLE `matters`
				ADD COLUMN `origin` VARCHAR(20) NOT NULL DEFAULT 'enquiry' AFTER `restricted`,
				ADD CONSTRAINT `ck_matters_origin` CHECK (`origin` IN ('enquiry', 'import'))
			"
		] ) {
			queryExecute( sql, {}, options );
		}
	}

	function down( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		queryExecute( "ALTER TABLE `matters` DROP CONSTRAINT `ck_matters_origin`, DROP COLUMN `origin`", {}, options );
		queryExecute( "DROP TABLE IF EXISTS `data_import_records`", {}, options );
		queryExecute( "DROP TABLE IF EXISTS `data_imports`", {}, options );
	}

}
