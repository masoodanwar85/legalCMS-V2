/**
 * What a firm prints on its invoices, and the invoices it has emailed.
 *
 *   invoice_settings   one row per firm: the name, ABN, heading, how to pay and
 *                      closing text printed on every invoice
 *   invoice_emails     each time an invoice was emailed: to whom, what it said,
 *                      whether it went, and the exact PDF that was attached
 *
 * An emailed invoice is kept as sent. The invoice itself never changes, but its
 * PDF also shows the firm's details and what has been paid, which do.
 *
 * `(firm_id, send_key)` is unique, so a double click cannot email a client
 * twice. There is no delete: a sent email is part of the record.
 */
component {

	function up( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		for ( var sql in [
			"
			CREATE TABLE `invoice_settings` (
				`id`              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`         BIGINT UNSIGNED NOT NULL,
				`legal_name`      VARCHAR(255)    NULL,
				`abn`             CHAR(11)        NULL,
				`heading`         VARCHAR(50)     NULL,
				`payment_details` VARCHAR(2000)   NULL,
				`closing_text`    TEXT            NULL,
				`version`         INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`      DATETIME        NOT NULL,
				`updated_at`      DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_invoice_settings_firm` (`firm_id`),
				CONSTRAINT `fk_invoice_settings_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `invoice_emails` (
				`id`              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`         BIGINT UNSIGNED NOT NULL,
				`invoice_id`      BIGINT UNSIGNED NOT NULL,
				`sent_to`         VARCHAR(2000)   NOT NULL,
				`copied_to`       VARCHAR(2000)   NULL,
				`reply_to`        VARCHAR(191)    NULL,
				`subject`         VARCHAR(255)    NOT NULL,
				`body`            TEXT            NOT NULL,
				`status`          VARCHAR(20)     NOT NULL,
				`file_name`       VARCHAR(255)    NOT NULL,
				`stored_file_id`  BIGINT UNSIGNED NULL,
				`send_key`        VARCHAR(100)    NOT NULL,
				`sent_by_user_id` BIGINT UNSIGNED NULL,
				`sent_by_name`    VARCHAR(150)    NOT NULL,
				`version`         INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`      DATETIME        NOT NULL,
				`updated_at`      DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_invoice_emails_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_invoice_emails_send_key` (`firm_id`, `send_key`),
				KEY `ix_invoice_emails_invoice` (`invoice_id`, `firm_id`),
				KEY `ix_invoice_emails_stored_file` (`stored_file_id`, `firm_id`),
				CONSTRAINT `ck_invoice_emails_status` CHECK (`status` IN ('sending', 'sent', 'logged', 'failed')),
				CONSTRAINT `fk_invoice_emails_invoice`
					FOREIGN KEY (`invoice_id`, `firm_id`) REFERENCES `invoices` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_invoice_emails_stored_file`
					FOREIGN KEY (`stored_file_id`, `firm_id`) REFERENCES `stored_files` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_invoice_emails_sent_by`
					FOREIGN KEY (`sent_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			"
		] ) {
			queryExecute( sql, {}, options );
		}
	}

	function down( schema, qb ){
		for ( var table in [ "invoice_emails", "invoice_settings" ] ) {
			queryExecute( "DROP TABLE IF EXISTS `#table#`", {}, arguments.schema.getDefaultOptions() );
		}
	}

}
