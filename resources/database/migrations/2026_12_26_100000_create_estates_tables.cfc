/**
 * Wills, probate and estate administration (plan modules E01 to E03).
 *
 *   wills                        one client's will or codicil: drafted, approved, signed, retired
 *   will_appointments            executors, trustees, guardians
 *   will_gifts                   particular gifts, and what each depends on
 *   will_residue_shares          who takes the rest, as fractions of it
 *   custody_records              original documents the firm holds, and who each was handed to
 *   estates                      a person who has died, and their estate
 *   estate_matters               the matters that work on an estate (a matter has one estate at most)
 *   probate_applications         an application for a grant
 *   probate_requisitions         what the court asked about an application, and the answer
 *   probate_grants               a grant, whether or not the firm applied for it
 *   estate_assets                what the person owned
 *   estate_valuations            what an asset was worth on a day (insert-only)
 *   estate_liabilities           what the estate owes
 *   estate_entitlements          who is entitled to what, and who checked it
 *   estate_distribution_plans    a proposal to pay beneficiaries, approved before anything is paid
 *   estate_distribution_lines    each beneficiary's amount in a plan
 *   estate_journals              money in and out of the estate (never edited; reversed)
 *   estate_journal_lines         the debits and credits of a journal
 *
 * The plan's estate_realisations, estate_income, estate_expenses and
 * estate_distributions are kinds of journal here, so an amount is kept once.
 *
 * Estate money is the whole estate's, wherever it is held. It is not trust
 * accounting and shares no table with it.
 *
 * Rows under a will or an estate reach the firm through it, as the matter
 * tables do: a second key to `firms` on each would push deleting a firm
 * closer to MySQL's limit on the tables one cascade may touch. What a journal
 * is about (an asset, a debt, a plan's line) is SET NULL, so that no delete
 * can ever take a posting with it.
 *
 * Requires MySQL 8.0.16+ (enforced CHECK).
 */
component {

	function up( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		for ( var sql in [
			table( "wills", "
				`matter_id`           BIGINT UNSIGNED NOT NULL,
				`client_id`           BIGINT UNSIGNED NOT NULL,
				`testator_name`       VARCHAR(255)    NOT NULL,
				`kind`                VARCHAR(20)     NOT NULL DEFAULT 'will',
				`background`          TEXT            NULL,
				`funeral_wishes`      TEXT            NULL,
				`other_wishes`        TEXT            NULL,
				`status`              VARCHAR(20)     NOT NULL DEFAULT 'draft',
				`approved_at`         DATETIME        NULL,
				`approved_by_user_id` BIGINT UNSIGNED NULL,
				`approved_by_name`    VARCHAR(150)    NULL,
				`approval_note`       VARCHAR(1000)   NULL,
				`signed_on`           DATE            NULL,
				`signed_at_place`     VARCHAR(255)    NULL,
				`witness_names`       VARCHAR(500)    NULL,
				`signing_note`        VARCHAR(1000)   NULL,
				`retired_on`          DATE            NULL,
				`retired_reason`      VARCHAR(1000)   NULL,
				`created_by_user_id`  BIGINT UNSIGNED NULL,
				`created_by_name`     VARCHAR(150)    NOT NULL,
				KEY `ix_wills_matter` (`matter_id`, `firm_id`),
				KEY `ix_wills_client` (`client_id`, `firm_id`),
				KEY `ix_wills_firm` (`firm_id`, `status`),
				CONSTRAINT `ck_wills_kind` CHECK (`kind` IN ('will', 'codicil')),
				CONSTRAINT `ck_wills_status` CHECK (`status` IN ('draft', 'approved', 'signed', 'retired')),
				CONSTRAINT `ck_wills_approved` CHECK (`status` <> 'approved' OR ( `approved_at` IS NOT NULL AND `approved_by_name` IS NOT NULL )),
				CONSTRAINT `ck_wills_signed` CHECK (`status` <> 'signed' OR ( `signed_on` IS NOT NULL AND `approved_at` IS NOT NULL )),
				CONSTRAINT `ck_wills_retired` CHECK (`status` <> 'retired' OR ( `retired_on` IS NOT NULL AND `retired_reason` IS NOT NULL )),
				CONSTRAINT `fk_wills_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_wills_client`
					FOREIGN KEY (`client_id`, `firm_id`) REFERENCES `clients` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_wills_approved_by` FOREIGN KEY (`approved_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_wills_created_by` FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			" ),
			table( "will_appointments", "
				`will_id`     BIGINT UNSIGNED NOT NULL,
				`role`        VARCHAR(30)     NOT NULL,
				`contact_id`  BIGINT UNSIGNED NULL,
				`person_name` VARCHAR(255)    NOT NULL,
				`note`        VARCHAR(1000)   NULL,
				`sort_order`  INT UNSIGNED    NOT NULL,
				KEY `ix_will_appointments_will` (`will_id`, `firm_id`),
				CONSTRAINT `ck_will_appointments_role` CHECK (`role` IN (
					'executor', 'substitute_executor', 'trustee', 'guardian', 'substitute_guardian', 'other'
				)),
				" & childOf( "will_appointments", "will_id", "wills" ) & ",
				" & contactKey( "will_appointments" )
			),
			table( "will_gifts", "
				`will_id`        BIGINT UNSIGNED NOT NULL,
				`kind`           VARCHAR(20)     NOT NULL,
				`description`    VARCHAR(2000)   NOT NULL,
				`amount`         DECIMAL(19,4)   NULL,
				`contact_id`     BIGINT UNSIGNED NULL,
				`recipient_name` VARCHAR(255)    NOT NULL,
				`condition_text` VARCHAR(1000)   NULL,
				`if_fails`       VARCHAR(1000)   NULL,
				`sort_order`     INT UNSIGNED    NOT NULL,
				KEY `ix_will_gifts_will` (`will_id`, `firm_id`),
				CONSTRAINT `ck_will_gifts_kind` CHECK (`kind` IN ('money', 'property', 'item', 'other')),
				CONSTRAINT `ck_will_gifts_amount` CHECK (`amount` IS NULL OR `amount` > 0),
				" & childOf( "will_gifts", "will_id", "wills" ) & ",
				" & contactKey( "will_gifts" )
			),
			table( "will_residue_shares", "
				`will_id`           BIGINT UNSIGNED NOT NULL,
				`contact_id`        BIGINT UNSIGNED NULL,
				`recipient_name`    VARCHAR(255)    NOT NULL,
				`share_numerator`   INT UNSIGNED    NOT NULL,
				`share_denominator` INT UNSIGNED    NOT NULL,
				`condition_text`    VARCHAR(1000)   NULL,
				`if_fails`          VARCHAR(1000)   NULL,
				`sort_order`        INT UNSIGNED    NOT NULL,
				KEY `ix_will_residue_shares_will` (`will_id`, `firm_id`),
				CONSTRAINT `ck_will_residue_shares_share` CHECK (`share_numerator` > 0 AND `share_numerator` <= `share_denominator`),
				" & childOf( "will_residue_shares", "will_id", "wills" ) & ",
				" & contactKey( "will_residue_shares" )
			),
			table( "custody_records", "
				`matter_id`          BIGINT UNSIGNED NOT NULL,
				`will_id`            BIGINT UNSIGNED NULL,
				`kind`               VARCHAR(30)     NOT NULL,
				`description`        VARCHAR(500)    NOT NULL,
				`owner_name`         VARCHAR(255)    NOT NULL,
				`packet_reference`   VARCHAR(100)    NULL,
				`location`           VARCHAR(255)    NOT NULL,
				`received_on`        DATE            NOT NULL,
				`received_from`      VARCHAR(255)    NOT NULL,
				`status`             VARCHAR(20)     NOT NULL DEFAULT 'held',
				`released_on`        DATE            NULL,
				`released_to`        VARCHAR(255)    NULL,
				`release_authority`  VARCHAR(1000)   NULL,
				`released_by_name`   VARCHAR(150)    NULL,
				`created_by_user_id` BIGINT UNSIGNED NULL,
				`created_by_name`    VARCHAR(150)    NOT NULL,
				KEY `ix_custody_records_matter` (`matter_id`, `firm_id`),
				KEY `ix_custody_records_firm` (`firm_id`, `status`),
				CONSTRAINT `ck_custody_records_kind` CHECK (`kind` IN ('will', 'codicil', 'power_of_attorney', 'deed', 'grant', 'other')),
				CONSTRAINT `ck_custody_records_status` CHECK (`status` IN ('held', 'released')),
				CONSTRAINT `ck_custody_records_released` CHECK (`status` <> 'released' OR (
					`released_on` IS NOT NULL AND `released_to` IS NOT NULL AND `release_authority` IS NOT NULL
				)),
				CONSTRAINT `fk_custody_records_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_custody_records_will` FOREIGN KEY (`will_id`) REFERENCES `wills` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_custody_records_created_by` FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			" ),
			table( "estates", "
				`contact_id`         BIGINT UNSIGNED NULL,
				`deceased_name`      VARCHAR(255)    NOT NULL,
				`date_of_death`      DATE            NOT NULL,
				`last_address`       VARCHAR(500)    NULL,
				`will_basis`         VARCHAR(20)     NOT NULL DEFAULT 'unknown',
				`will_dated`         DATE            NULL,
				`will_id`            BIGINT UNSIGNED NULL,
				`note`               TEXT            NULL,
				`created_by_user_id` BIGINT UNSIGNED NULL,
				`created_by_name`    VARCHAR(150)    NOT NULL,
				KEY `ix_estates_firm` (`firm_id`, `deceased_name`),
				CONSTRAINT `ck_estates_will_basis` CHECK (`will_basis` IN ('will', 'no_will', 'unknown')),
				CONSTRAINT `fk_estates_firm` FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_estates_will` FOREIGN KEY (`will_id`) REFERENCES `wills` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_estates_created_by` FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
				" & contactKey( "estates" )
			),
			table( "estate_matters", "
				`estate_id` BIGINT UNSIGNED NOT NULL,
				`matter_id` BIGINT UNSIGNED NOT NULL,
				UNIQUE KEY `uq_estate_matters_matter_id` (`matter_id`),
				KEY `ix_estate_matters_estate` (`estate_id`, `firm_id`),
				KEY `ix_estate_matters_matter` (`matter_id`, `firm_id`),
				" & childOf( "estate_matters", "estate_id", "estates" ) & ",
				CONSTRAINT `fk_estate_matters_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE
			" ),
			table( "probate_applications", "
				`estate_id`           BIGINT UNSIGNED NOT NULL,
				`grant_kind`          VARCHAR(40)     NOT NULL,
				`applicant_names`     VARCHAR(1000)   NOT NULL,
				`court_name`          VARCHAR(255)    NOT NULL,
				`court_reference`     VARCHAR(100)    NULL,
				`notice_published_on` DATE            NULL,
				`notice_reference`    VARCHAR(255)    NULL,
				`note`                VARCHAR(2000)   NULL,
				`status`              VARCHAR(20)     NOT NULL DEFAULT 'preparing',
				`lodged_on`           DATE            NULL,
				`decided_on`          DATE            NULL,
				`outcome_note`        VARCHAR(1000)   NULL,
				KEY `ix_probate_applications_estate` (`estate_id`, `firm_id`),
				" & grantKindCheck( "probate_applications" ) & ",
				CONSTRAINT `ck_probate_applications_status` CHECK (`status` IN ('preparing', 'lodged', 'granted', 'refused', 'withdrawn')),
				CONSTRAINT `ck_probate_applications_lodged` CHECK (`status` NOT IN ('lodged', 'granted', 'refused') OR `lodged_on` IS NOT NULL),
				CONSTRAINT `ck_probate_applications_decided` CHECK (`status` NOT IN ('granted', 'refused', 'withdrawn') OR `decided_on` IS NOT NULL),
				" & childOf( "probate_applications", "estate_id", "estates" )
			),
			table( "probate_requisitions", "
				`application_id` BIGINT UNSIGNED NOT NULL,
				`raised_on`      DATE            NOT NULL,
				`respond_by`     DATE            NULL,
				`details`        TEXT            NOT NULL,
				`answered_on`    DATE            NULL,
				`answer`         TEXT            NULL,
				KEY `ix_probate_requisitions_application` (`application_id`, `firm_id`),
				CONSTRAINT `ck_probate_requisitions_answered` CHECK (( `answered_on` IS NULL ) = ( `answer` IS NULL )),
				" & childOf( "probate_requisitions", "application_id", "probate_applications" )
			),
			table( "probate_grants", "
				`estate_id`       BIGINT UNSIGNED NOT NULL,
				`application_id`  BIGINT UNSIGNED NULL,
				`grant_kind`      VARCHAR(40)     NOT NULL,
				`granted_on`      DATE            NOT NULL,
				`granted_to`      VARCHAR(1000)   NOT NULL,
				`court_name`      VARCHAR(255)    NOT NULL,
				`grant_reference` VARCHAR(100)    NULL,
				`note`            VARCHAR(2000)   NULL,
				UNIQUE KEY `uq_probate_grants_application_id` (`application_id`),
				KEY `ix_probate_grants_estate` (`estate_id`, `firm_id`),
				" & grantKindCheck( "probate_grants" ) & ",
				" & childOf( "probate_grants", "estate_id", "estates" ) & ",
				CONSTRAINT `fk_probate_grants_application` FOREIGN KEY (`application_id`) REFERENCES `probate_applications` (`id`) ON DELETE SET NULL
			" ),
			table( "estate_assets", "
				`estate_id`      BIGINT UNSIGNED NOT NULL,
				`kind`           VARCHAR(30)     NOT NULL,
				`description`    VARCHAR(500)    NOT NULL,
				`reference`      VARCHAR(255)    NULL,
				`in_estate`      TINYINT(1)      NOT NULL DEFAULT 1,
				`ownership_note` VARCHAR(1000)   NULL,
				KEY `ix_estate_assets_estate` (`estate_id`, `firm_id`),
				CONSTRAINT `ck_estate_assets_kind` CHECK (`kind` IN (
					'real_property', 'bank_account', 'shares', 'superannuation', 'insurance', 'vehicle', 'personal', 'business', 'other'
				)),
				" & childOf( "estate_assets", "estate_id", "estates" )
			),
			table( "estate_valuations", "
				`asset_id`         BIGINT UNSIGNED NOT NULL,
				`valued_on`        DATE            NOT NULL,
				`amount`           DECIMAL(19,4)   NOT NULL,
				`basis`            VARCHAR(30)     NOT NULL,
				`source`           VARCHAR(500)    NOT NULL,
				`recorded_by_name` VARCHAR(150)    NOT NULL,
				KEY `ix_estate_valuations_asset` (`asset_id`, `firm_id`, `valued_on`),
				CONSTRAINT `ck_estate_valuations_basis` CHECK (`basis` IN ('date_of_death', 'current', 'estimate')),
				CONSTRAINT `ck_estate_valuations_amount` CHECK (`amount` >= 0),
				" & childOf( "estate_valuations", "asset_id", "estate_assets" )
			),
			table( "estate_liabilities", "
				`estate_id`     BIGINT UNSIGNED NOT NULL,
				`creditor_name` VARCHAR(255)    NOT NULL,
				`description`   VARCHAR(500)    NOT NULL,
				`amount`        DECIMAL(19,4)   NOT NULL,
				`status`        VARCHAR(20)     NOT NULL DEFAULT 'claimed',
				`note`          VARCHAR(1000)   NULL,
				KEY `ix_estate_liabilities_estate` (`estate_id`, `firm_id`),
				CONSTRAINT `ck_estate_liabilities_status` CHECK (`status` IN ('claimed', 'accepted', 'rejected')),
				CONSTRAINT `ck_estate_liabilities_amount` CHECK (`amount` > 0),
				" & childOf( "estate_liabilities", "estate_id", "estates" )
			),
			table( "estate_entitlements", "
				`estate_id`           BIGINT UNSIGNED NOT NULL,
				`contact_id`          BIGINT UNSIGNED NULL,
				`beneficiary_name`    VARCHAR(255)    NOT NULL,
				`entitlement`         VARCHAR(1000)   NOT NULL,
				`basis`               VARCHAR(30)     NOT NULL,
				`source_note`         VARCHAR(500)    NOT NULL,
				`verified_at`         DATETIME        NULL,
				`verified_by_user_id` BIGINT UNSIGNED NULL,
				`verified_by_name`    VARCHAR(150)    NULL,
				KEY `ix_estate_entitlements_estate` (`estate_id`, `firm_id`),
				CONSTRAINT `ck_estate_entitlements_basis` CHECK (`basis` IN ('will', 'intestacy', 'court_order', 'agreement', 'other')),
				CONSTRAINT `ck_estate_entitlements_verified` CHECK (( `verified_at` IS NULL ) = ( `verified_by_name` IS NULL )),
				" & childOf( "estate_entitlements", "estate_id", "estates" ) & ",
				CONSTRAINT `fk_estate_entitlements_verified_by` FOREIGN KEY (`verified_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
				" & contactKey( "estate_entitlements" )
			),
			table( "estate_distribution_plans", "
				`estate_id`             BIGINT UNSIGNED NOT NULL,
				`plan_number`           INT UNSIGNED    NOT NULL,
				`title`                 VARCHAR(255)    NOT NULL,
				`reserve_amount`        DECIMAL(19,4)   NOT NULL DEFAULT 0,
				`reserve_reason`        VARCHAR(1000)   NULL,
				`status`                VARCHAR(20)     NOT NULL DEFAULT 'draft',
				`available_at_approval` DECIMAL(19,4)   NULL,
				`approved_on`           DATE            NULL,
				`approved_by_user_id`   BIGINT UNSIGNED NULL,
				`approved_by_name`      VARCHAR(150)    NULL,
				`approval_note`         VARCHAR(1000)   NULL,
				`created_by_name`       VARCHAR(150)    NOT NULL,
				UNIQUE KEY `uq_estate_distribution_plans_number` (`estate_id`, `plan_number`),
				KEY `ix_estate_distribution_plans_estate` (`estate_id`, `firm_id`),
				CONSTRAINT `ck_estate_distribution_plans_status` CHECK (`status` IN ('draft', 'approved', 'superseded', 'discarded')),
				CONSTRAINT `ck_estate_distribution_plans_reserve` CHECK (`reserve_amount` >= 0),
				CONSTRAINT `ck_estate_distribution_plans_approved` CHECK (`status` NOT IN ('approved', 'superseded') OR (
					`approved_on` IS NOT NULL AND `approved_by_name` IS NOT NULL AND `available_at_approval` IS NOT NULL
				)),
				" & childOf( "estate_distribution_plans", "estate_id", "estates" ) & ",
				CONSTRAINT `fk_estate_distribution_plans_approved_by` FOREIGN KEY (`approved_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			" ),
			table( "estate_distribution_lines", "
				`plan_id`        BIGINT UNSIGNED NOT NULL,
				`entitlement_id` BIGINT UNSIGNED NOT NULL,
				`amount`         DECIMAL(19,4)   NOT NULL,
				UNIQUE KEY `uq_estate_distribution_lines_entitlement` (`plan_id`, `entitlement_id`),
				KEY `ix_estate_distribution_lines_plan` (`plan_id`, `firm_id`),
				KEY `ix_estate_distribution_lines_entitlement` (`entitlement_id`, `firm_id`),
				CONSTRAINT `ck_estate_distribution_lines_amount` CHECK (`amount` > 0),
				" & childOf( "estate_distribution_lines", "plan_id", "estate_distribution_plans" ) & ",
				CONSTRAINT `fk_estate_distribution_lines_entitlement`
					FOREIGN KEY (`entitlement_id`, `firm_id`) REFERENCES `estate_entitlements` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE
			" ),
			table( "estate_journals", "
				`estate_id`            BIGINT UNSIGNED NOT NULL,
				`journal_number`       INT UNSIGNED    NOT NULL,
				`kind`                 VARCHAR(30)     NOT NULL,
				`journal_date`         DATE            NOT NULL,
				`amount`               DECIMAL(19,4)   NOT NULL,
				`counterparty_name`    VARCHAR(255)    NOT NULL,
				`description`          VARCHAR(500)    NOT NULL,
				`reference`            VARCHAR(100)    NULL,
				`asset_id`             BIGINT UNSIGNED NULL,
				`liability_id`         BIGINT UNSIGNED NULL,
				`entitlement_id`       BIGINT UNSIGNED NULL,
				`distribution_line_id` BIGINT UNSIGNED NULL,
				`reverses_id`          BIGINT UNSIGNED NULL,
				`status`               VARCHAR(20)     NOT NULL DEFAULT 'posted',
				`idempotency_key`      VARCHAR(100)    NOT NULL,
				`posted_by_user_id`    BIGINT UNSIGNED NULL,
				`posted_by_name`       VARCHAR(150)    NOT NULL,
				UNIQUE KEY `uq_estate_journals_number` (`estate_id`, `journal_number`),
				UNIQUE KEY `uq_estate_journals_firm_idempotency_key` (`firm_id`, `idempotency_key`),
				UNIQUE KEY `uq_estate_journals_reverses_id` (`reverses_id`),
				KEY `ix_estate_journals_estate` (`estate_id`, `firm_id`, `journal_date`),
				CONSTRAINT `ck_estate_journals_kind` CHECK (`kind` IN (
					'realisation', 'income', 'expense', 'liability_payment', 'distribution', 'transfer_in_kind'
				)),
				CONSTRAINT `ck_estate_journals_status` CHECK (`status` IN ('posted', 'reversed')),
				CONSTRAINT `ck_estate_journals_amount` CHECK (`amount` > 0),
				" & childOf( "estate_journals", "estate_id", "estates" ) & ",
				CONSTRAINT `fk_estate_journals_asset` FOREIGN KEY (`asset_id`) REFERENCES `estate_assets` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_estate_journals_liability` FOREIGN KEY (`liability_id`) REFERENCES `estate_liabilities` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_estate_journals_entitlement` FOREIGN KEY (`entitlement_id`) REFERENCES `estate_entitlements` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_estate_journals_line` FOREIGN KEY (`distribution_line_id`) REFERENCES `estate_distribution_lines` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_estate_journals_reverses` FOREIGN KEY (`reverses_id`) REFERENCES `estate_journals` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_estate_journals_posted_by` FOREIGN KEY (`posted_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			" ),
			table( "estate_journal_lines", "
				`journal_id` BIGINT UNSIGNED NOT NULL,
				`account`    VARCHAR(20)     NOT NULL,
				`debit`      DECIMAL(19,4)   NOT NULL DEFAULT 0,
				`credit`     DECIMAL(19,4)   NOT NULL DEFAULT 0,
				KEY `ix_estate_journal_lines_journal` (`journal_id`, `firm_id`),
				CONSTRAINT `ck_estate_journal_lines_account` CHECK (`account` IN ('cash', 'assets', 'income', 'expenses', 'liabilities', 'distributions')),
				CONSTRAINT `ck_estate_journal_lines_one_side` CHECK (( `debit` > 0 AND `credit` = 0 ) OR ( `credit` > 0 AND `debit` = 0 )),
				" & childOf( "estate_journal_lines", "journal_id", "estate_journals" )
			)
		] ) {
			queryExecute( sql, {}, options );
		}
	}

	function down( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		for ( var name in [
			"estate_journal_lines",
			"estate_journals",
			"estate_distribution_lines",
			"estate_distribution_plans",
			"estate_entitlements",
			"estate_liabilities",
			"estate_valuations",
			"estate_assets",
			"probate_grants",
			"probate_requisitions",
			"probate_applications",
			"estate_matters",
			"estates",
			"custody_records",
			"will_residue_shares",
			"will_gifts",
			"will_appointments",
			"wills"
		] ) {
			queryExecute( "DROP TABLE IF EXISTS `#name#`", {}, options );
		}
	}

	/* ----------------------------------------------------------- the parts every table repeats */

	private string function table( required string name, required string body ){
		return "
			CREATE TABLE `#arguments.name#` (
				`id`         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`    BIGINT UNSIGNED NOT NULL,
				`version`    INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at` DATETIME        NOT NULL,
				`updated_at` DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_#arguments.name#_id_firm` (`id`, `firm_id`),
				#arguments.body#
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci";
	}

	private string function childOf( required string name, required string column, required string parent ){
		return "CONSTRAINT `fk_#arguments.name#_#arguments.column#`
			FOREIGN KEY (`#arguments.column#`, `firm_id`) REFERENCES `#arguments.parent#` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE";
	}

	/** The contact is a link only: the name is kept beside it, so it survives the contact. */
	private string function contactKey( required string name ){
		return "CONSTRAINT `fk_#arguments.name#_contact` FOREIGN KEY (`contact_id`) REFERENCES `contacts` (`id`) ON DELETE SET NULL";
	}

	private string function grantKindCheck( required string name ){
		return "CONSTRAINT `ck_#arguments.name#_kind` CHECK (`grant_kind` IN (
			'probate', 'administration', 'administration_with_will', 'reseal', 'other'
		))";
	}

}
