/**
 * Billing (plan modules C01 Legal Costs and Agreements, C02 Time Recording,
 * C03 Disbursement Management and C04 Billing and Receivables).
 *
 *   staff_billing_rates               a fee earner's hourly rate from a date; never edited
 *   charging_rules                    how a matter is charged from a date: hourly or fixed fee,
 *                                     the billing unit, an optional matter rate; never edited
 *   cost_estimates                    each estimate of a matter's legal costs, numbered; never edited
 *   cost_disclosures                  a record that costs were disclosed: when, how, to whom
 *   cost_agreements                   each version of a matter's costs agreement, drafted then signed
 *   time_entries                      work done, with the rate and amount fixed when it was recorded
 *   timer_sessions                    a running timer; stopping it makes a time entry
 *   time_adjustments                  a write-up or write-down of an unbilled entry; insert-only
 *   disbursements                     costs paid for a matter, and who paid them: firm, trust or client
 *   disbursement_documents            the receipt or tax invoice behind a disbursement
 *   invoices                          a bill: a draft reserves its charges, issuing fixes it for good
 *   invoice_lines                     what a bill charges, with GST worked out per line
 *   invoice_time_allocations          which time entry a line bills; a time entry is billed once
 *   invoice_disbursement_allocations  which disbursement a line bills; billed once
 *   payments                          money received from a client (office money, not trust)
 *   payment_allocations               how much of a payment settles which invoice
 *   credit_notes                      a reduction of an issued invoice; the invoice itself never changes
 *
 * **Money is DECIMAL(19,4)**, rounded to cents half-up by the service.
 * Balances are never stored: what an invoice still owes is its total less
 * the payments allocated to it and its credit notes.
 *
 * **A charge is billed once.** `invoice_time_allocations.time_entry_id` and
 * `invoice_disbursement_allocations.disbursement_id` are unique, so two
 * invoices drafted at the same moment cannot both take the same charge: the
 * second insert fails and is refused. Discarding a draft removes its
 * allocations with it, which frees the charges.
 *
 * **History is not rewritten.** A new rate or charging rule starts on a date
 * and changes nothing already recorded: each time entry keeps the rate it was
 * charged at. An issued invoice, its lines, a payment and a credit note have
 * no delete; a payment entered in error is reversed, an invoice is credited.
 *
 * Child rows use composite `(x_id, firm_id)` CASCADE keys, so a row can never
 * point into another firm. Links to rows the service checks itself (a
 * document, a client, an estimate) are single-column SET NULL keys. Who did
 * something is a SET NULL key to `users`, with the name kept beside it.
 *
 * Requires MySQL 8.0.16+ (enforced CHECK, functional index).
 */
component {

	function up( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		for ( var sql in [
			"
			CREATE TABLE `staff_billing_rates` (
				`id`                 BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`            BIGINT UNSIGNED NOT NULL,
				`staff_id`           BIGINT UNSIGNED NOT NULL,
				`effective_from`     DATE            NOT NULL,
				`hourly_rate`        DECIMAL(19,4)   NOT NULL,
				`note`               VARCHAR(500)    NULL,
				`created_by_user_id` BIGINT UNSIGNED NULL,
				`created_by_name`    VARCHAR(150)    NULL,
				`version`            INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`         DATETIME        NOT NULL,
				`updated_at`         DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_staff_billing_rates_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_staff_billing_rates_effective_from` (`firm_id`, `staff_id`, `effective_from`),
				KEY `ix_staff_billing_rates_staff` (`staff_id`, `firm_id`),
				CONSTRAINT `ck_staff_billing_rates_rate` CHECK (`hourly_rate` >= 0),
				CONSTRAINT `fk_staff_billing_rates_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_staff_billing_rates_staff`
					FOREIGN KEY (`staff_id`, `firm_id`) REFERENCES `staff` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_staff_billing_rates_created_by`
					FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `charging_rules` (
				`id`                   BIGINT UNSIGNED  NOT NULL AUTO_INCREMENT,
				`firm_id`              BIGINT UNSIGNED  NOT NULL,
				`matter_id`            BIGINT UNSIGNED  NOT NULL,
				`effective_from`       DATE             NOT NULL,
				`basis`                VARCHAR(20)      NOT NULL,
				`billing_unit_minutes` TINYINT UNSIGNED NOT NULL DEFAULT 6,
				`hourly_rate`          DECIMAL(19,4)    NULL,
				`fixed_fee_amount`     DECIMAL(19,4)    NULL,
				`note`                 VARCHAR(500)     NULL,
				`created_by_user_id`   BIGINT UNSIGNED  NULL,
				`created_by_name`      VARCHAR(150)     NULL,
				`version`              INT UNSIGNED     NOT NULL DEFAULT 1,
				`created_at`           DATETIME         NOT NULL,
				`updated_at`           DATETIME         NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_charging_rules_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_charging_rules_effective_from` (`firm_id`, `matter_id`, `effective_from`),
				KEY `ix_charging_rules_matter` (`matter_id`, `firm_id`),
				CONSTRAINT `ck_charging_rules_basis` CHECK (`basis` IN ('hourly', 'fixed_fee')),
				CONSTRAINT `ck_charging_rules_unit` CHECK (`billing_unit_minutes` BETWEEN 1 AND 60),
				CONSTRAINT `ck_charging_rules_amounts` CHECK (
					( `hourly_rate` IS NULL OR `hourly_rate` >= 0 ) AND ( `fixed_fee_amount` IS NULL OR `fixed_fee_amount` >= 0 )
				),
				CONSTRAINT `fk_charging_rules_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_charging_rules_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_charging_rules_created_by`
					FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `cost_estimates` (
				`id`                 BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`            BIGINT UNSIGNED NOT NULL,
				`matter_id`          BIGINT UNSIGNED NOT NULL,
				`version_number`     INT UNSIGNED    NOT NULL,
				`amount_ex_gst`      DECIMAL(19,4)   NOT NULL,
				`basis`              TEXT            NOT NULL,
				`provided_on`        DATE            NOT NULL,
				`created_by_user_id` BIGINT UNSIGNED NULL,
				`created_by_name`    VARCHAR(150)    NULL,
				`version`            INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`         DATETIME        NOT NULL,
				`updated_at`         DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_cost_estimates_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_cost_estimates_number` (`firm_id`, `matter_id`, `version_number`),
				KEY `ix_cost_estimates_matter` (`matter_id`, `firm_id`),
				CONSTRAINT `ck_cost_estimates_amount` CHECK (`amount_ex_gst` >= 0),
				CONSTRAINT `fk_cost_estimates_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_cost_estimates_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_cost_estimates_created_by`
					FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `cost_disclosures` (
				`id`                 BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`            BIGINT UNSIGNED NOT NULL,
				`matter_id`          BIGINT UNSIGNED NOT NULL,
				`disclosed_on`       DATE            NOT NULL,
				`method`             VARCHAR(20)     NOT NULL,
				`recipient_name`     VARCHAR(255)    NOT NULL,
				`cost_estimate_id`   BIGINT UNSIGNED NULL,
				`document_id`        BIGINT UNSIGNED NULL,
				`summary`            TEXT            NULL,
				`created_by_user_id` BIGINT UNSIGNED NULL,
				`created_by_name`    VARCHAR(150)    NULL,
				`version`            INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`         DATETIME        NOT NULL,
				`updated_at`         DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_cost_disclosures_id_firm` (`id`, `firm_id`),
				KEY `ix_cost_disclosures_matter` (`matter_id`, `firm_id`),
				CONSTRAINT `ck_cost_disclosures_method` CHECK (`method` IN ('letter', 'email', 'in_person', 'other')),
				CONSTRAINT `fk_cost_disclosures_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_cost_disclosures_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_cost_disclosures_estimate`
					FOREIGN KEY (`cost_estimate_id`) REFERENCES `cost_estimates` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_cost_disclosures_document`
					FOREIGN KEY (`document_id`) REFERENCES `documents` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_cost_disclosures_created_by`
					FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `cost_agreements` (
				`id`                 BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`            BIGINT UNSIGNED NOT NULL,
				`matter_id`          BIGINT UNSIGNED NOT NULL,
				`version_number`     INT UNSIGNED    NOT NULL,
				`title`              VARCHAR(255)    NOT NULL,
				`status`             VARCHAR(20)     NOT NULL DEFAULT 'draft',
				`document_id`        BIGINT UNSIGNED NULL,
				`terms_summary`      TEXT            NULL,
				`signed_on`          DATE            NULL,
				`signed_by_name`     VARCHAR(255)    NULL,
				`evidence_note`      VARCHAR(1000)   NULL,
				`recorded_signed_by_user_id` BIGINT UNSIGNED NULL,
				`recorded_signed_by_name`    VARCHAR(150)    NULL,
				`created_by_user_id` BIGINT UNSIGNED NULL,
				`created_by_name`    VARCHAR(150)    NULL,
				`version`            INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`         DATETIME        NOT NULL,
				`updated_at`         DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_cost_agreements_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_cost_agreements_number` (`firm_id`, `matter_id`, `version_number`),
				KEY `ix_cost_agreements_matter` (`matter_id`, `firm_id`),
				CONSTRAINT `ck_cost_agreements_status` CHECK (`status` IN ('draft', 'signed', 'superseded')),
				CONSTRAINT `ck_cost_agreements_signed` CHECK (`status` = 'draft' OR ( `signed_on` IS NOT NULL AND `signed_by_name` IS NOT NULL )),
				CONSTRAINT `fk_cost_agreements_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_cost_agreements_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_cost_agreements_document`
					FOREIGN KEY (`document_id`) REFERENCES `documents` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_cost_agreements_signed_recorder`
					FOREIGN KEY (`recorded_signed_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_cost_agreements_created_by`
					FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `time_entries` (
				`id`                    BIGINT UNSIGNED  NOT NULL AUTO_INCREMENT,
				`firm_id`               BIGINT UNSIGNED  NOT NULL,
				`matter_id`             BIGINT UNSIGNED  NOT NULL,
				`staff_id`              BIGINT UNSIGNED  NOT NULL,
				`work_date`             DATE             NOT NULL,
				`duration_minutes`      INT UNSIGNED     NOT NULL,
				`actual_seconds`        INT UNSIGNED     NULL,
				`chargeable_minutes`    INT UNSIGNED     NOT NULL,
				`billing_unit_minutes`  TINYINT UNSIGNED NOT NULL,
				`description`           VARCHAR(2000)    NOT NULL,
				`charge_basis`          VARCHAR(20)      NOT NULL,
				`hourly_rate`           DECIMAL(19,4)    NOT NULL DEFAULT 0,
				`amount`                DECIMAL(19,4)    NOT NULL DEFAULT 0,
				`charging_rule_id`      BIGINT UNSIGNED  NULL,
				`staff_billing_rate_id` BIGINT UNSIGNED  NULL,
				`status`                VARCHAR(20)      NOT NULL DEFAULT 'open',
				`write_off_reason`      VARCHAR(500)     NULL,
				`created_by_user_id`    BIGINT UNSIGNED  NULL,
				`created_by_name`       VARCHAR(150)     NULL,
				`version`               INT UNSIGNED     NOT NULL DEFAULT 1,
				`created_at`            DATETIME         NOT NULL,
				`updated_at`            DATETIME         NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_time_entries_id_firm` (`id`, `firm_id`),
				KEY `ix_time_entries_matter` (`matter_id`, `firm_id`, `work_date`),
				KEY `ix_time_entries_staff` (`staff_id`, `firm_id`, `work_date`),
				CONSTRAINT `ck_time_entries_basis` CHECK (`charge_basis` IN ('hourly', 'fixed_fee', 'no_charge')),
				CONSTRAINT `ck_time_entries_status` CHECK (`status` IN ('open', 'written_off')),
				CONSTRAINT `ck_time_entries_minutes` CHECK (`duration_minutes` BETWEEN 1 AND 1440 AND `chargeable_minutes` >= `duration_minutes`),
				CONSTRAINT `ck_time_entries_amounts` CHECK (`hourly_rate` >= 0 AND `amount` >= 0),
				CONSTRAINT `fk_time_entries_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_time_entries_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_time_entries_staff`
					FOREIGN KEY (`staff_id`, `firm_id`) REFERENCES `staff` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_time_entries_rule`
					FOREIGN KEY (`charging_rule_id`) REFERENCES `charging_rules` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_time_entries_rate`
					FOREIGN KEY (`staff_billing_rate_id`) REFERENCES `staff_billing_rates` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_time_entries_created_by`
					FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `timer_sessions` (
				`id`            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`       BIGINT UNSIGNED NOT NULL,
				`staff_id`      BIGINT UNSIGNED NOT NULL,
				`matter_id`     BIGINT UNSIGNED NOT NULL,
				`description`   VARCHAR(2000)   NULL,
				`started_at`    DATETIME        NOT NULL,
				`stopped_at`    DATETIME        NULL,
				`time_entry_id` BIGINT UNSIGNED NULL,
				`version`       INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`    DATETIME        NOT NULL,
				`updated_at`    DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_timer_sessions_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_timer_sessions_running` ( ( CASE WHEN `stopped_at` IS NULL THEN `staff_id` END ) ),
				KEY `ix_timer_sessions_staff` (`staff_id`, `firm_id`),
				KEY `ix_timer_sessions_matter` (`matter_id`, `firm_id`),
				CONSTRAINT `fk_timer_sessions_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_timer_sessions_staff`
					FOREIGN KEY (`staff_id`, `firm_id`) REFERENCES `staff` (`id`, `firm_id`) ON DELETE CASCADE,
				CONSTRAINT `fk_timer_sessions_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_timer_sessions_entry`
					FOREIGN KEY (`time_entry_id`) REFERENCES `time_entries` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `time_adjustments` (
				`id`                 BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`            BIGINT UNSIGNED NOT NULL,
				`time_entry_id`      BIGINT UNSIGNED NOT NULL,
				`amount_change`      DECIMAL(19,4)   NOT NULL,
				`reason`             VARCHAR(500)    NOT NULL,
				`created_by_user_id` BIGINT UNSIGNED NULL,
				`created_by_name`    VARCHAR(150)    NULL,
				`version`            INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`         DATETIME        NOT NULL,
				`updated_at`         DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_time_adjustments_id_firm` (`id`, `firm_id`),
				KEY `ix_time_adjustments_entry` (`time_entry_id`, `firm_id`),
				CONSTRAINT `ck_time_adjustments_change` CHECK (`amount_change` <> 0),
				CONSTRAINT `fk_time_adjustments_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_time_adjustments_entry`
					FOREIGN KEY (`time_entry_id`, `firm_id`) REFERENCES `time_entries` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_time_adjustments_created_by`
					FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `disbursements` (
				`id`                 BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`            BIGINT UNSIGNED NOT NULL,
				`matter_id`          BIGINT UNSIGNED NOT NULL,
				`incurred_on`        DATE            NOT NULL,
				`description`        VARCHAR(500)    NOT NULL,
				`supplier`           VARCHAR(255)    NULL,
				`amount_ex_gst`      DECIMAL(19,4)   NOT NULL,
				`tax_code`           VARCHAR(20)     NOT NULL,
				`gst_amount`         DECIMAL(19,4)   NOT NULL DEFAULT 0,
				`paid_from`          VARCHAR(20)     NOT NULL,
				`status`             VARCHAR(20)     NOT NULL DEFAULT 'open',
				`write_off_reason`   VARCHAR(500)    NULL,
				`created_by_user_id` BIGINT UNSIGNED NULL,
				`created_by_name`    VARCHAR(150)    NULL,
				`version`            INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`         DATETIME        NOT NULL,
				`updated_at`         DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_disbursements_id_firm` (`id`, `firm_id`),
				KEY `ix_disbursements_matter` (`matter_id`, `firm_id`, `incurred_on`),
				CONSTRAINT `ck_disbursements_tax` CHECK (`tax_code` IN ('gst', 'gst_free')),
				CONSTRAINT `ck_disbursements_paid_from` CHECK (`paid_from` IN ('firm', 'trust', 'client')),
				CONSTRAINT `ck_disbursements_status` CHECK (`status` IN ('open', 'written_off')),
				CONSTRAINT `ck_disbursements_amounts` CHECK (`amount_ex_gst` > 0 AND `gst_amount` >= 0),
				CONSTRAINT `fk_disbursements_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_disbursements_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_disbursements_created_by`
					FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `disbursement_documents` (
				`id`              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`         BIGINT UNSIGNED NOT NULL,
				`disbursement_id` BIGINT UNSIGNED NOT NULL,
				`document_id`     BIGINT UNSIGNED NOT NULL,
				`version`         INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`      DATETIME        NOT NULL,
				`updated_at`      DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_disbursement_documents_pair` (`disbursement_id`, `document_id`),
				KEY `ix_disbursement_documents_disbursement` (`disbursement_id`, `firm_id`),
				KEY `ix_disbursement_documents_document` (`document_id`, `firm_id`),
				CONSTRAINT `fk_disbursement_documents_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_disbursement_documents_disbursement`
					FOREIGN KEY (`disbursement_id`, `firm_id`) REFERENCES `disbursements` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_disbursement_documents_document`
					FOREIGN KEY (`document_id`, `firm_id`) REFERENCES `documents` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `invoices` (
				`id`                 BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`            BIGINT UNSIGNED NOT NULL,
				`matter_id`          BIGINT UNSIGNED NOT NULL,
				`invoice_number`     VARCHAR(40)     NULL,
				`status`             VARCHAR(20)     NOT NULL DEFAULT 'draft',
				`bill_to_client_id`  BIGINT UNSIGNED NULL,
				`bill_to_name`       VARCHAR(255)    NULL,
				`gst_rate`           DECIMAL(7,4)    NOT NULL,
				`issued_on`          DATE            NULL,
				`due_on`             DATE            NULL,
				`subtotal_ex_gst`    DECIMAL(19,4)   NULL,
				`gst_total`          DECIMAL(19,4)   NULL,
				`total`              DECIMAL(19,4)   NULL,
				`notes`              VARCHAR(2000)   NULL,
				`issue_key`          VARCHAR(100)    NULL,
				`issued_by_user_id`  BIGINT UNSIGNED NULL,
				`issued_by_name`     VARCHAR(150)    NULL,
				`created_by_user_id` BIGINT UNSIGNED NULL,
				`created_by_name`    VARCHAR(150)    NULL,
				`version`            INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`         DATETIME        NOT NULL,
				`updated_at`         DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_invoices_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_invoices_invoice_number` (`firm_id`, `invoice_number`),
				KEY `ix_invoices_matter` (`matter_id`, `firm_id`),
				KEY `ix_invoices_firm_status` (`firm_id`, `status`, `issued_on`),
				CONSTRAINT `ck_invoices_status` CHECK (`status` IN ('draft', 'issued')),
				CONSTRAINT `ck_invoices_issued` CHECK (
					`status` = 'draft'
					OR ( `invoice_number` IS NOT NULL AND `issued_on` IS NOT NULL AND `total` IS NOT NULL
					     AND `subtotal_ex_gst` IS NOT NULL AND `gst_total` IS NOT NULL )
				),
				CONSTRAINT `fk_invoices_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_invoices_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_invoices_bill_to`
					FOREIGN KEY (`bill_to_client_id`) REFERENCES `clients` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_invoices_issued_by`
					FOREIGN KEY (`issued_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_invoices_created_by`
					FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `invoice_lines` (
				`id`               BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`          BIGINT UNSIGNED NOT NULL,
				`invoice_id`       BIGINT UNSIGNED NOT NULL,
				`kind`             VARCHAR(20)     NOT NULL,
				`description`      VARCHAR(2000)   NOT NULL,
				`work_date`        DATE            NULL,
				`minutes`          INT UNSIGNED    NULL,
				`amount_ex_gst`    DECIMAL(19,4)   NOT NULL,
				`tax_code`         VARCHAR(20)     NOT NULL,
				`gst_amount`       DECIMAL(19,4)   NOT NULL,
				`version`          INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`       DATETIME        NOT NULL,
				`updated_at`       DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_invoice_lines_id_firm` (`id`, `firm_id`),
				KEY `ix_invoice_lines_invoice` (`invoice_id`, `firm_id`),
				CONSTRAINT `ck_invoice_lines_kind` CHECK (`kind` IN ('time', 'disbursement', 'fee', 'other')),
				CONSTRAINT `ck_invoice_lines_tax` CHECK (`tax_code` IN ('gst', 'gst_free')),
				CONSTRAINT `ck_invoice_lines_amounts` CHECK (`amount_ex_gst` >= 0 AND `gst_amount` >= 0),
				CONSTRAINT `fk_invoice_lines_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_invoice_lines_invoice`
					FOREIGN KEY (`invoice_id`, `firm_id`) REFERENCES `invoices` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `invoice_time_allocations` (
				`id`              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`         BIGINT UNSIGNED NOT NULL,
				`invoice_id`      BIGINT UNSIGNED NOT NULL,
				`invoice_line_id` BIGINT UNSIGNED NOT NULL,
				`time_entry_id`   BIGINT UNSIGNED NOT NULL,
				`amount`          DECIMAL(19,4)   NOT NULL,
				`version`         INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`      DATETIME        NOT NULL,
				`updated_at`      DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_invoice_time_allocations_entry` (`time_entry_id`),
				KEY `ix_invoice_time_allocations_invoice` (`invoice_id`, `firm_id`),
				KEY `ix_invoice_time_allocations_line` (`invoice_line_id`, `firm_id`),
				KEY `ix_invoice_time_allocations_entry_firm` (`time_entry_id`, `firm_id`),
				CONSTRAINT `fk_invoice_time_allocations_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_invoice_time_allocations_invoice`
					FOREIGN KEY (`invoice_id`, `firm_id`) REFERENCES `invoices` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_invoice_time_allocations_line`
					FOREIGN KEY (`invoice_line_id`, `firm_id`) REFERENCES `invoice_lines` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_invoice_time_allocations_entry`
					FOREIGN KEY (`time_entry_id`, `firm_id`) REFERENCES `time_entries` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `invoice_disbursement_allocations` (
				`id`              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`         BIGINT UNSIGNED NOT NULL,
				`invoice_id`      BIGINT UNSIGNED NOT NULL,
				`invoice_line_id` BIGINT UNSIGNED NOT NULL,
				`disbursement_id` BIGINT UNSIGNED NOT NULL,
				`amount`          DECIMAL(19,4)   NOT NULL,
				`version`         INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`      DATETIME        NOT NULL,
				`updated_at`      DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_invoice_disbursement_allocations_disbursement` (`disbursement_id`),
				KEY `ix_invoice_disbursement_allocations_invoice` (`invoice_id`, `firm_id`),
				KEY `ix_invoice_disbursement_allocations_line` (`invoice_line_id`, `firm_id`),
				KEY `ix_invoice_disbursement_allocations_d_firm` (`disbursement_id`, `firm_id`),
				CONSTRAINT `fk_invoice_disbursement_allocations_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_invoice_disbursement_allocations_invoice`
					FOREIGN KEY (`invoice_id`, `firm_id`) REFERENCES `invoices` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_invoice_disbursement_allocations_line`
					FOREIGN KEY (`invoice_line_id`, `firm_id`) REFERENCES `invoice_lines` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_invoice_disbursement_allocations_d`
					FOREIGN KEY (`disbursement_id`, `firm_id`) REFERENCES `disbursements` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `payments` (
				`id`                  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`             BIGINT UNSIGNED NOT NULL,
				`received_on`         DATE            NOT NULL,
				`amount`              DECIMAL(19,4)   NOT NULL,
				`method`              VARCHAR(20)     NOT NULL,
				`reference`           VARCHAR(255)    NULL,
				`payer_client_id`     BIGINT UNSIGNED NULL,
				`payer_name`          VARCHAR(255)    NULL,
				`note`                VARCHAR(1000)   NULL,
				`idempotency_key`     VARCHAR(100)    NULL,
				`status`              VARCHAR(20)     NOT NULL DEFAULT 'received',
				`reversed_at`         DATETIME        NULL,
				`reversal_reason`     VARCHAR(500)    NULL,
				`reversed_by_user_id` BIGINT UNSIGNED NULL,
				`reversed_by_name`    VARCHAR(150)    NULL,
				`created_by_user_id`  BIGINT UNSIGNED NULL,
				`created_by_name`     VARCHAR(150)    NULL,
				`version`             INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`          DATETIME        NOT NULL,
				`updated_at`          DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_payments_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_payments_idempotency_key` (`firm_id`, `idempotency_key`),
				KEY `ix_payments_firm_received` (`firm_id`, `received_on`),
				CONSTRAINT `ck_payments_amount` CHECK (`amount` > 0),
				CONSTRAINT `ck_payments_method` CHECK (`method` IN ('eft', 'card', 'cheque', 'cash', 'other')),
				CONSTRAINT `ck_payments_status` CHECK (`status` IN ('received', 'reversed')),
				CONSTRAINT `ck_payments_reversal` CHECK (`status` = 'received' OR ( `reversed_at` IS NOT NULL AND `reversal_reason` IS NOT NULL )),
				CONSTRAINT `fk_payments_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_payments_payer`
					FOREIGN KEY (`payer_client_id`) REFERENCES `clients` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_payments_reversed_by`
					FOREIGN KEY (`reversed_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_payments_created_by`
					FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `payment_allocations` (
				`id`         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`    BIGINT UNSIGNED NOT NULL,
				`payment_id` BIGINT UNSIGNED NOT NULL,
				`invoice_id` BIGINT UNSIGNED NOT NULL,
				`amount`     DECIMAL(19,4)   NOT NULL,
				`version`    INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at` DATETIME        NOT NULL,
				`updated_at` DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_payment_allocations_pair` (`payment_id`, `invoice_id`),
				KEY `ix_payment_allocations_payment` (`payment_id`, `firm_id`),
				KEY `ix_payment_allocations_invoice` (`invoice_id`, `firm_id`),
				CONSTRAINT `ck_payment_allocations_amount` CHECK (`amount` > 0),
				CONSTRAINT `fk_payment_allocations_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_payment_allocations_payment`
					FOREIGN KEY (`payment_id`, `firm_id`) REFERENCES `payments` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_payment_allocations_invoice`
					FOREIGN KEY (`invoice_id`, `firm_id`) REFERENCES `invoices` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `credit_notes` (
				`id`                 BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`            BIGINT UNSIGNED NOT NULL,
				`invoice_id`         BIGINT UNSIGNED NOT NULL,
				`credit_number`      VARCHAR(40)     NOT NULL,
				`issued_on`          DATE            NOT NULL,
				`amount_ex_gst`      DECIMAL(19,4)   NOT NULL,
				`gst_amount`         DECIMAL(19,4)   NOT NULL,
				`total`              DECIMAL(19,4)   NOT NULL,
				`reason`             VARCHAR(1000)   NOT NULL,
				`created_by_user_id` BIGINT UNSIGNED NULL,
				`created_by_name`    VARCHAR(150)    NULL,
				`version`            INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`         DATETIME        NOT NULL,
				`updated_at`         DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_credit_notes_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_credit_notes_credit_number` (`firm_id`, `credit_number`),
				KEY `ix_credit_notes_invoice` (`invoice_id`, `firm_id`),
				CONSTRAINT `ck_credit_notes_amounts` CHECK (`total` > 0 AND `amount_ex_gst` >= 0 AND `gst_amount` >= 0),
				CONSTRAINT `fk_credit_notes_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_credit_notes_invoice`
					FOREIGN KEY (`invoice_id`, `firm_id`) REFERENCES `invoices` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_credit_notes_created_by`
					FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			"
		] ) {
			queryExecute( sql, {}, options );
		}
	}

	function down( schema, qb ){
		for ( var table in [
			"credit_notes",
			"payment_allocations",
			"payments",
			"invoice_disbursement_allocations",
			"invoice_time_allocations",
			"invoice_lines",
			"invoices",
			"disbursement_documents",
			"disbursements",
			"time_adjustments",
			"timer_sessions",
			"time_entries",
			"cost_agreements",
			"cost_disclosures",
			"cost_estimates",
			"charging_rules",
			"staff_billing_rates"
		] ) {
			queryExecute( "DROP TABLE IF EXISTS `#table#`", {}, arguments.schema.getDefaultOptions() );
		}
	}

}
