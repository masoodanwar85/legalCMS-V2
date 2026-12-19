/**
 * Trust accounting (plan module C05): the law practice's general trust
 * account, a ledger for each person on each matter, and every receipt,
 * payment and transfer of trust money, recorded once and never changed.
 *
 *   trust_accounts         a general trust account held with a bank
 *   trust_ledgers          a ledger for one person in one matter, numbered per account
 *   trust_transactions     a receipt, payment or transfer, numbered per account and kind;
 *                          a mistake is put right by a reversing transaction, never an edit
 *   trust_entries          what a transaction does to each ledger: + money held, - money paid out;
 *                          a transfer's entries add up to nothing
 *   trust_authorities      the written authority a payment or transfer relies on
 *   trust_reconciliations  a month-end reconciliation of bank, cash book and ledgers, as it was made
 *   trust_statements       a trust account statement given to a person, as it was given
 *
 * **Balances are never stored.** A ledger's balance is the sum of its
 * entries; the cash book balance is the sum of the account's entries. A
 * reconciliation and a statement keep the figures they showed on the day,
 * as the record of what was done, and are never edited.
 *
 * **Nothing is deleted or edited.** Transactions and entries have no delete
 * and no update except the one that marks a transaction reversed; a
 * reversal is a new, numbered transaction (Uniform General Rules r 40(2)(e)
 * as we read it: no amendment except by a separate recorded transaction).
 *
 * **Numbering.** Receipts, payments and transfers are numbered per account
 * and kind (r 36(5) consecutive receipts; r 46(4) consecutive journal
 * entries). The service takes the number while holding the account's row,
 * so numbers have no gaps and two postings cannot share one.
 *
 * Child rows use composite `(x_id, firm_id)` CASCADE keys, so a row can never
 * point into another firm. Optional links (a client, an invoice, a document,
 * the office payment a costs withdrawal made, an authority, the transaction
 * reversed) are single-column SET NULL keys that the service checks.
 *
 * Requires MySQL 8.0.16+ (enforced CHECK).
 */
component {

	function up( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		for ( var sql in [
			"
			CREATE TABLE `trust_accounts` (
				`id`                 BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`            BIGINT UNSIGNED NOT NULL,
				`account_kind`       VARCHAR(20)     NOT NULL DEFAULT 'general',
				`account_name`       VARCHAR(200)    NOT NULL,
				`institution_name`   VARCHAR(150)    NOT NULL,
				`bsb`                VARCHAR(7)      NOT NULL,
				`account_number`     VARCHAR(20)     NOT NULL,
				`opened_on`          DATE            NOT NULL,
				`closed_on`          DATE            NULL,
				`status`             VARCHAR(20)     NOT NULL DEFAULT 'open',
				`note`               VARCHAR(1000)   NULL,
				`created_by_user_id` BIGINT UNSIGNED NULL,
				`created_by_name`    VARCHAR(150)    NULL,
				`version`            INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`         DATETIME        NOT NULL,
				`updated_at`         DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_trust_accounts_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_trust_accounts_number` (`firm_id`, `bsb`, `account_number`),
				CONSTRAINT `ck_trust_accounts_kind` CHECK (`account_kind` IN ('general')),
				CONSTRAINT `ck_trust_accounts_status` CHECK (`status` IN ('open', 'closed')),
				CONSTRAINT `ck_trust_accounts_closed` CHECK (`status` = 'open' OR `closed_on` IS NOT NULL),
				CONSTRAINT `fk_trust_accounts_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_trust_accounts_created_by`
					FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `trust_ledgers` (
				`id`                 BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`            BIGINT UNSIGNED NOT NULL,
				`trust_account_id`   BIGINT UNSIGNED NOT NULL,
				`ledger_number`      INT UNSIGNED    NOT NULL,
				`matter_id`          BIGINT UNSIGNED NOT NULL,
				`client_id`          BIGINT UNSIGNED NULL,
				`person_name`        VARCHAR(255)    NOT NULL,
				`person_address`     VARCHAR(500)    NOT NULL,
				`matter_description` VARCHAR(500)    NOT NULL,
				`status`             VARCHAR(20)     NOT NULL DEFAULT 'open',
				`closed_on`          DATE            NULL,
				`created_by_user_id` BIGINT UNSIGNED NULL,
				`created_by_name`    VARCHAR(150)    NULL,
				`version`            INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`         DATETIME        NOT NULL,
				`updated_at`         DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_trust_ledgers_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_trust_ledgers_number` (`firm_id`, `trust_account_id`, `ledger_number`),
				KEY `ix_trust_ledgers_account` (`trust_account_id`, `firm_id`),
				KEY `ix_trust_ledgers_matter` (`matter_id`, `firm_id`),
				CONSTRAINT `ck_trust_ledgers_status` CHECK (`status` IN ('open', 'closed')),
				CONSTRAINT `ck_trust_ledgers_closed` CHECK (`status` = 'open' OR `closed_on` IS NOT NULL),
				CONSTRAINT `fk_trust_ledgers_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_trust_ledgers_account`
					FOREIGN KEY (`trust_account_id`, `firm_id`) REFERENCES `trust_accounts` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_trust_ledgers_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_trust_ledgers_client`
					FOREIGN KEY (`client_id`) REFERENCES `clients` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_trust_ledgers_created_by`
					FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `trust_authorities` (
				`id`                 BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`            BIGINT UNSIGNED NOT NULL,
				`ledger_id`          BIGINT UNSIGNED NOT NULL,
				`basis`              VARCHAR(30)     NOT NULL,
				`invoice_id`         BIGINT UNSIGNED NULL,
				`document_id`        BIGINT UNSIGNED NULL,
				`given_by_name`      VARCHAR(255)    NOT NULL,
				`given_on`           DATE            NOT NULL,
				`effective_on`       DATE            NOT NULL,
				`amount_limit`       DECIMAL(19,4)   NOT NULL,
				`payee_name`         VARCHAR(255)    NULL,
				`description`        VARCHAR(1000)   NOT NULL,
				`status`             VARCHAR(20)     NOT NULL DEFAULT 'active',
				`revoked_at`         DATETIME        NULL,
				`revoked_reason`     VARCHAR(500)    NULL,
				`created_by_user_id` BIGINT UNSIGNED NULL,
				`created_by_name`    VARCHAR(150)    NULL,
				`version`            INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`         DATETIME        NOT NULL,
				`updated_at`         DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_trust_authorities_id_firm` (`id`, `firm_id`),
				KEY `ix_trust_authorities_ledger` (`ledger_id`, `firm_id`),
				CONSTRAINT `ck_trust_authorities_basis` CHECK (`basis` IN ('costs_bill', 'costs_instruction', 'client_direction', 'reimbursement', 'other_written')),
				CONSTRAINT `ck_trust_authorities_amount` CHECK (`amount_limit` > 0),
				CONSTRAINT `ck_trust_authorities_dates` CHECK (`effective_on` >= `given_on`),
				CONSTRAINT `ck_trust_authorities_status` CHECK (`status` IN ('active', 'revoked')),
				CONSTRAINT `ck_trust_authorities_revoked` CHECK (`status` = 'active' OR ( `revoked_at` IS NOT NULL AND `revoked_reason` IS NOT NULL )),
				CONSTRAINT `fk_trust_authorities_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_trust_authorities_ledger`
					FOREIGN KEY (`ledger_id`, `firm_id`) REFERENCES `trust_ledgers` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_trust_authorities_invoice`
					FOREIGN KEY (`invoice_id`) REFERENCES `invoices` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_trust_authorities_document`
					FOREIGN KEY (`document_id`) REFERENCES `documents` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_trust_authorities_created_by`
					FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `trust_transactions` (
				`id`                    BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`               BIGINT UNSIGNED NOT NULL,
				`trust_account_id`      BIGINT UNSIGNED NOT NULL,
				`kind`                  VARCHAR(20)     NOT NULL,
				`transaction_number`    INT UNSIGNED    NOT NULL,
				`transaction_date`      DATE            NOT NULL,
				`amount`                DECIMAL(19,4)   NOT NULL,
				`payment_form`          VARCHAR(20)     NULL,
				`counterparty_name`     VARCHAR(255)    NULL,
				`counterparty_reference` VARCHAR(100)   NULL,
				`drawer_name`           VARCHAR(255)    NULL,
				`drawer_bank`           VARCHAR(150)    NULL,
				`drawer_branch`         VARCHAR(150)    NULL,
				`deposited_on`          DATE            NULL,
				`purpose`               VARCHAR(500)    NOT NULL,
				`authority_id`          BIGINT UNSIGNED NULL,
				`invoice_id`            BIGINT UNSIGNED NULL,
				`office_payment_id`     BIGINT UNSIGNED NULL,
				`reverses_id`           BIGINT UNSIGNED NULL,
				`status`                VARCHAR(20)     NOT NULL DEFAULT 'posted',
				`idempotency_key`       VARCHAR(100)    NOT NULL,
				`prepared_by_user_id`   BIGINT UNSIGNED NULL,
				`prepared_by_name`      VARCHAR(150)    NULL,
				`authorised_by_user_id` BIGINT UNSIGNED NULL,
				`authorised_by_name`    VARCHAR(150)    NULL,
				`version`               INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`            DATETIME        NOT NULL,
				`updated_at`            DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_trust_transactions_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_trust_transactions_number` (`firm_id`, `trust_account_id`, `kind`, `transaction_number`),
				UNIQUE KEY `uq_trust_transactions_idempotency_key` (`firm_id`, `idempotency_key`),
				UNIQUE KEY `uq_trust_transactions_reverses` (`reverses_id`),
				KEY `ix_trust_transactions_account_date` (`trust_account_id`, `firm_id`, `transaction_date`),
				KEY `ix_trust_transactions_authority` (`authority_id`),
				CONSTRAINT `ck_trust_transactions_kind` CHECK (`kind` IN ('receipt', 'payment', 'transfer')),
				CONSTRAINT `ck_trust_transactions_amount` CHECK (`amount` > 0),
				CONSTRAINT `ck_trust_transactions_form` CHECK (`payment_form` IS NULL OR `payment_form` IN ('cash', 'cheque', 'eft', 'direct_deposit', 'other')),
				CONSTRAINT `ck_trust_transactions_status` CHECK (`status` IN ('posted', 'reversed')),
				CONSTRAINT `fk_trust_transactions_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_trust_transactions_account`
					FOREIGN KEY (`trust_account_id`, `firm_id`) REFERENCES `trust_accounts` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_trust_transactions_authority`
					FOREIGN KEY (`authority_id`) REFERENCES `trust_authorities` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_trust_transactions_invoice`
					FOREIGN KEY (`invoice_id`) REFERENCES `invoices` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_trust_transactions_office_payment`
					FOREIGN KEY (`office_payment_id`) REFERENCES `payments` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_trust_transactions_reverses`
					FOREIGN KEY (`reverses_id`) REFERENCES `trust_transactions` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_trust_transactions_prepared_by`
					FOREIGN KEY (`prepared_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_trust_transactions_authorised_by`
					FOREIGN KEY (`authorised_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `trust_entries` (
				`id`             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`        BIGINT UNSIGNED NOT NULL,
				`transaction_id` BIGINT UNSIGNED NOT NULL,
				`ledger_id`      BIGINT UNSIGNED NOT NULL,
				`amount`         DECIMAL(19,4)   NOT NULL,
				`version`        INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`     DATETIME        NOT NULL,
				`updated_at`     DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_trust_entries_id_firm` (`id`, `firm_id`),
				KEY `ix_trust_entries_transaction` (`transaction_id`, `firm_id`),
				KEY `ix_trust_entries_ledger` (`ledger_id`, `firm_id`),
				CONSTRAINT `ck_trust_entries_amount` CHECK (`amount` <> 0),
				CONSTRAINT `fk_trust_entries_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_trust_entries_transaction`
					FOREIGN KEY (`transaction_id`, `firm_id`) REFERENCES `trust_transactions` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_trust_entries_ledger`
					FOREIGN KEY (`ledger_id`, `firm_id`) REFERENCES `trust_ledgers` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `trust_reconciliations` (
				`id`                    BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`               BIGINT UNSIGNED NOT NULL,
				`trust_account_id`      BIGINT UNSIGNED NOT NULL,
				`period_end`            DATE            NOT NULL,
				`statement_balance`     DECIMAL(19,4)   NOT NULL,
				`outstanding_deposits`  DECIMAL(19,4)   NOT NULL DEFAULT 0,
				`unpresented_payments`  DECIMAL(19,4)   NOT NULL DEFAULT 0,
				`other_adjustments`     DECIMAL(19,4)   NOT NULL DEFAULT 0,
				`adjustments_note`      VARCHAR(1000)   NULL,
				`adjusted_bank_balance` DECIMAL(19,4)   NOT NULL,
				`cash_book_balance`     DECIMAL(19,4)   NOT NULL,
				`ledger_trial_balance`  DECIMAL(19,4)   NOT NULL,
				`ledgers_in_debit`      INT UNSIGNED    NOT NULL DEFAULT 0,
				`balanced`              TINYINT(1)      NOT NULL,
				`prepared_on`           DATE            NOT NULL,
				`prepared_by_user_id`   BIGINT UNSIGNED NULL,
				`prepared_by_name`      VARCHAR(150)    NULL,
				`reviewed_at`           DATETIME        NULL,
				`reviewed_by_user_id`   BIGINT UNSIGNED NULL,
				`reviewed_by_name`      VARCHAR(150)    NULL,
				`review_note`           VARCHAR(1000)   NULL,
				`version`               INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`            DATETIME        NOT NULL,
				`updated_at`            DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_trust_reconciliations_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_trust_reconciliations_period` (`firm_id`, `trust_account_id`, `period_end`),
				KEY `ix_trust_reconciliations_account` (`trust_account_id`, `firm_id`),
				CONSTRAINT `ck_trust_reconciliations_amounts` CHECK (`outstanding_deposits` >= 0 AND `unpresented_payments` >= 0),
				CONSTRAINT `fk_trust_reconciliations_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_trust_reconciliations_account`
					FOREIGN KEY (`trust_account_id`, `firm_id`) REFERENCES `trust_accounts` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_trust_reconciliations_prepared_by`
					FOREIGN KEY (`prepared_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_trust_reconciliations_reviewed_by`
					FOREIGN KEY (`reviewed_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `trust_statements` (
				`id`                 BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`            BIGINT UNSIGNED NOT NULL,
				`ledger_id`          BIGINT UNSIGNED NOT NULL,
				`period_from`        DATE            NOT NULL,
				`period_to`          DATE            NOT NULL,
				`reason`             VARCHAR(20)     NOT NULL,
				`issued_on`          DATE            NOT NULL,
				`sent_to_name`       VARCHAR(255)    NOT NULL,
				`opening_balance`    DECIMAL(19,4)   NOT NULL,
				`closing_balance`    DECIMAL(19,4)   NOT NULL,
				`entry_count`        INT UNSIGNED    NOT NULL,
				`created_by_user_id` BIGINT UNSIGNED NULL,
				`created_by_name`    VARCHAR(150)    NULL,
				`version`            INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`         DATETIME        NOT NULL,
				`updated_at`         DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_trust_statements_id_firm` (`id`, `firm_id`),
				KEY `ix_trust_statements_ledger` (`ledger_id`, `firm_id`),
				CONSTRAINT `ck_trust_statements_reason` CHECK (`reason` IN ('completion', 'request', 'annual', 'other')),
				CONSTRAINT `ck_trust_statements_period` CHECK (`period_to` >= `period_from`),
				CONSTRAINT `fk_trust_statements_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_trust_statements_ledger`
					FOREIGN KEY (`ledger_id`, `firm_id`) REFERENCES `trust_ledgers` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_trust_statements_created_by`
					FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			// A costs withdrawal from trust settles an invoice as an office payment of this method.
			"ALTER TABLE `payments` DROP CHECK `ck_payments_method`",
			"ALTER TABLE `payments` ADD CONSTRAINT `ck_payments_method` CHECK (`method` IN ('eft', 'card', 'cheque', 'cash', 'other', 'trust'))"
		] ) {
			queryExecute( sql, {}, options );
		}
	}

	function down( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		queryExecute( "UPDATE `payments` SET `method` = 'other' WHERE `method` = 'trust'", {}, options );
		queryExecute( "ALTER TABLE `payments` DROP CHECK `ck_payments_method`", {}, options );
		queryExecute( "ALTER TABLE `payments` ADD CONSTRAINT `ck_payments_method` CHECK (`method` IN ('eft', 'card', 'cheque', 'cash', 'other'))", {}, options );

		for ( var table in [
			"trust_statements",
			"trust_reconciliations",
			"trust_entries",
			"trust_transactions",
			"trust_authorities",
			"trust_ledgers",
			"trust_accounts"
		] ) {
			queryExecute( "DROP TABLE IF EXISTS `#table#`", {}, options );
		}
	}

}
