/**
 * Trust controls and deadlines (plan module C05):
 *
 *   trust_payment_requests  a payment one person prepared, until another
 *                           authorises it (it is then posted to
 *                           trust_transactions) or it is rejected. It has no
 *                           number and no entries: a payment that was never
 *                           made is not in the cash book.
 *   trust_holidays          the days a firm does not count as working days,
 *                           besides weekends. The firm records them: which
 *                           days are public holidays is declared year by year.
 *   trust_authorities       gains the day the person was given the bill, from
 *                           which the time to object runs (r 42(3)).
 */
component {

	function up( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		for ( var sql in [
			"
			CREATE TABLE `trust_payment_requests` (
				`id`                  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`             BIGINT UNSIGNED NOT NULL,
				`ledger_id`           BIGINT UNSIGNED NOT NULL,
				`authority_id`        BIGINT UNSIGNED NOT NULL,
				`invoice_id`          BIGINT UNSIGNED NULL,
				`amount`              DECIMAL(19,4)   NOT NULL,
				`paid_on`             DATE            NOT NULL,
				`payment_form`        VARCHAR(20)     NOT NULL,
				`payee_name`          VARCHAR(255)    NOT NULL,
				`reference`           VARCHAR(100)    NOT NULL,
				`purpose`             VARCHAR(500)    NOT NULL,
				`status`              VARCHAR(20)     NOT NULL DEFAULT 'pending',
				`idempotency_key`     VARCHAR(100)    NOT NULL,
				`prepared_by_user_id` BIGINT UNSIGNED NULL,
				`prepared_by_name`    VARCHAR(150)    NULL,
				`decided_at`          DATETIME        NULL,
				`decided_by_user_id`  BIGINT UNSIGNED NULL,
				`decided_by_name`     VARCHAR(150)    NULL,
				`rejected_reason`     VARCHAR(500)    NULL,
				`transaction_id`      BIGINT UNSIGNED NULL,
				`version`             INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`          DATETIME        NOT NULL,
				`updated_at`          DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_trust_payment_requests_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_trust_payment_requests_idempotency_key` (`firm_id`, `idempotency_key`),
				KEY `ix_trust_payment_requests_status` (`firm_id`, `status`),
				KEY `ix_trust_payment_requests_ledger` (`ledger_id`, `firm_id`),
				KEY `ix_trust_payment_requests_authority` (`authority_id`, `firm_id`),
				CONSTRAINT `ck_trust_payment_requests_amount` CHECK (`amount` > 0),
				CONSTRAINT `ck_trust_payment_requests_form` CHECK (`payment_form` IN ('cheque', 'eft')),
				CONSTRAINT `ck_trust_payment_requests_status` CHECK (`status` IN ('pending', 'authorised', 'rejected')),
				CONSTRAINT `ck_trust_payment_requests_decided` CHECK (`status` = 'pending' OR `decided_at` IS NOT NULL),
				CONSTRAINT `ck_trust_payment_requests_rejected` CHECK (`status` <> 'rejected' OR `rejected_reason` IS NOT NULL),
				CONSTRAINT `fk_trust_payment_requests_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_trust_payment_requests_ledger`
					FOREIGN KEY (`ledger_id`, `firm_id`) REFERENCES `trust_ledgers` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_trust_payment_requests_authority`
					FOREIGN KEY (`authority_id`, `firm_id`) REFERENCES `trust_authorities` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_trust_payment_requests_invoice`
					FOREIGN KEY (`invoice_id`) REFERENCES `invoices` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_trust_payment_requests_transaction`
					FOREIGN KEY (`transaction_id`) REFERENCES `trust_transactions` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_trust_payment_requests_prepared_by`
					FOREIGN KEY (`prepared_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_trust_payment_requests_decided_by`
					FOREIGN KEY (`decided_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `trust_holidays` (
				`id`         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`    BIGINT UNSIGNED NOT NULL,
				`holiday_on` DATE            NOT NULL,
				`name`       VARCHAR(150)    NOT NULL,
				`version`    INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at` DATETIME        NOT NULL,
				`updated_at` DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_trust_holidays_holiday_on` (`firm_id`, `holiday_on`),
				CONSTRAINT `fk_trust_holidays_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"ALTER TABLE `trust_authorities` ADD COLUMN `bill_given_on` DATE NULL AFTER `invoice_id`"
		] ) {
			queryExecute( sql, {}, options );
		}
	}

	function down( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		queryExecute( "ALTER TABLE `trust_authorities` DROP COLUMN `bill_given_on`", {}, options );
		queryExecute( "DROP TABLE IF EXISTS `trust_holidays`", {}, options );
		queryExecute( "DROP TABLE IF EXISTS `trust_payment_requests`", {}, options );
	}

}
