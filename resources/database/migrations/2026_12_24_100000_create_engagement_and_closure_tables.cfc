/**
 * Engagement and closure (plan modules B03 and B12).
 *
 *   engagements              what the firm was engaged to do, and what it was not
 *   engagement_matters       the matters an engagement covers (one or more)
 *   engagement_acceptances   each client's acceptance: when, how, by whom, the evidence (insert-only)
 *   instructions             what a client told the firm to do (insert-only: a change is a new row)
 *   closure_requests         one go at closing a matter: open, closed or cancelled
 *   closure_checks           what was found on that go, and why it was all right to close
 *   matter_closure_cycles    each closing of a matter, and its reopening (kept for good)
 *
 * The firm records what it agreed and what it checked. Nothing here says
 * that a record is enough in law.
 *
 * Rows under a matter reach the firm through the matter, as the group 8
 * tables do: a second key to `firms` on each would push deleting a firm
 * closer to MySQL's limit on the tables one cascade may touch.
 *
 * Matters already closed get a first cycle, so reopening them has something
 * to complete.
 *
 * Requires MySQL 8.0.16+ (enforced CHECK).
 */
component {

	function up( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		for ( var sql in [
			"
			CREATE TABLE `engagements` (
				`id`                     BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`                BIGINT UNSIGNED NOT NULL,
				`title`                  VARCHAR(255)    NOT NULL,
				`scope`                  TEXT            NOT NULL,
				`exclusions`             TEXT            NULL,
				`status`                 VARCHAR(20)     NOT NULL DEFAULT 'current',
				`replaces_engagement_id` BIGINT UNSIGNED NULL,
				`ended_on`               DATE            NULL,
				`ended_reason`           VARCHAR(1000)   NULL,
				`created_by_user_id`     BIGINT UNSIGNED NULL,
				`created_by_name`        VARCHAR(150)    NOT NULL,
				`version`                INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`             DATETIME        NOT NULL,
				`updated_at`             DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_engagements_id_firm` (`id`, `firm_id`),
				KEY `ix_engagements_firm` (`firm_id`, `status`),
				CONSTRAINT `ck_engagements_status` CHECK (`status` IN ('current', 'superseded', 'ended')),
				CONSTRAINT `ck_engagements_ended` CHECK (`status` <> 'ended' OR ( `ended_on` IS NOT NULL AND `ended_reason` IS NOT NULL )),
				CONSTRAINT `fk_engagements_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_engagements_replaces`
					FOREIGN KEY (`replaces_engagement_id`) REFERENCES `engagements` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_engagements_created_by`
					FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `engagement_matters` (
				`id`            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`       BIGINT UNSIGNED NOT NULL,
				`engagement_id` BIGINT UNSIGNED NOT NULL,
				`matter_id`     BIGINT UNSIGNED NOT NULL,
				`created_at`    DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_engagement_matters_pair` (`engagement_id`, `matter_id`),
				KEY `ix_engagement_matters_engagement` (`engagement_id`, `firm_id`),
				KEY `ix_engagement_matters_matter` (`matter_id`, `firm_id`),
				CONSTRAINT `fk_engagement_matters_engagement`
					FOREIGN KEY (`engagement_id`, `firm_id`) REFERENCES `engagements` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_engagement_matters_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `engagement_acceptances` (
				`id`                  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`             BIGINT UNSIGNED NOT NULL,
				`engagement_id`       BIGINT UNSIGNED NOT NULL,
				`client_id`           BIGINT UNSIGNED NOT NULL,
				`client_name`         VARCHAR(255)    NOT NULL,
				`accepted_on`         DATE            NOT NULL,
				`acceptance_method`   VARCHAR(30)     NOT NULL,
				`accepted_by_name`    VARCHAR(255)    NULL,
				`authority_note`      VARCHAR(1000)   NULL,
				`evidence_note`       VARCHAR(1000)   NULL,
				`recorded_by_user_id` BIGINT UNSIGNED NULL,
				`recorded_by_name`    VARCHAR(150)    NOT NULL,
				`version`             INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`          DATETIME        NOT NULL,
				`updated_at`          DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_engagement_acceptances_client` (`engagement_id`, `client_id`),
				KEY `ix_engagement_acceptances_engagement` (`engagement_id`, `firm_id`),
				KEY `ix_engagement_acceptances_client` (`client_id`, `firm_id`),
				CONSTRAINT `ck_engagement_acceptances_method` CHECK (`acceptance_method` IN (
					'signed', 'electronic_signature', 'email', 'in_person', 'phone', 'other'
				)),
				CONSTRAINT `fk_engagement_acceptances_engagement`
					FOREIGN KEY (`engagement_id`, `firm_id`) REFERENCES `engagements` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_engagement_acceptances_client`
					FOREIGN KEY (`client_id`, `firm_id`) REFERENCES `clients` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_engagement_acceptances_recorded_by`
					FOREIGN KEY (`recorded_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `instructions` (
				`id`                        BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`                   BIGINT UNSIGNED NOT NULL,
				`matter_id`                 BIGINT UNSIGNED NOT NULL,
				`client_id`                 BIGINT UNSIGNED NOT NULL,
				`client_name`               VARCHAR(255)    NOT NULL,
				`given_on`                  DATE            NOT NULL,
				`given_how`                 VARCHAR(30)     NOT NULL,
				`given_by_name`             VARCHAR(255)    NULL,
				`authority_note`            VARCHAR(1000)   NULL,
				`instruction`               TEXT            NOT NULL,
				`supersedes_instruction_id` BIGINT UNSIGNED NULL,
				`recorded_by_user_id`       BIGINT UNSIGNED NULL,
				`recorded_by_name`          VARCHAR(150)    NOT NULL,
				`version`                   INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`                DATETIME        NOT NULL,
				`updated_at`                DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_instructions_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_instructions_supersedes_instruction_id` (`supersedes_instruction_id`),
				KEY `ix_instructions_matter` (`matter_id`, `firm_id`),
				KEY `ix_instructions_client` (`client_id`, `firm_id`),
				CONSTRAINT `ck_instructions_how` CHECK (`given_how` IN ('in_person', 'phone', 'video', 'email', 'letter', 'other')),
				CONSTRAINT `fk_instructions_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_instructions_client`
					FOREIGN KEY (`client_id`, `firm_id`) REFERENCES `clients` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_instructions_supersedes`
					FOREIGN KEY (`supersedes_instruction_id`) REFERENCES `instructions` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_instructions_recorded_by`
					FOREIGN KEY (`recorded_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `closure_requests` (
				`id`                   BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`              BIGINT UNSIGNED NOT NULL,
				`matter_id`            BIGINT UNSIGNED NOT NULL,
				`status`               VARCHAR(20)     NOT NULL DEFAULT 'open',
				`outcome`              TEXT            NOT NULL,
				`requested_by_user_id` BIGINT UNSIGNED NULL,
				`requested_by_name`    VARCHAR(150)    NOT NULL,
				`decided_at`           DATETIME        NULL,
				`decided_by_user_id`   BIGINT UNSIGNED NULL,
				`decided_by_name`      VARCHAR(150)    NULL,
				`cancelled_reason`     VARCHAR(1000)   NULL,
				`version`              INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`           DATETIME        NOT NULL,
				`updated_at`           DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_closure_requests_id_firm` (`id`, `firm_id`),
				KEY `ix_closure_requests_matter` (`matter_id`, `firm_id`, `status`),
				CONSTRAINT `ck_closure_requests_status` CHECK (`status` IN ('open', 'closed', 'cancelled')),
				CONSTRAINT `ck_closure_requests_decided` CHECK (`status` = 'open' OR ( `decided_at` IS NOT NULL AND `decided_by_name` IS NOT NULL )),
				CONSTRAINT `ck_closure_requests_cancelled` CHECK (`status` <> 'cancelled' OR `cancelled_reason` IS NOT NULL),
				CONSTRAINT `fk_closure_requests_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_closure_requests_requested_by`
					FOREIGN KEY (`requested_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_closure_requests_decided_by`
					FOREIGN KEY (`decided_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `closure_checks` (
				`id`                 BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`            BIGINT UNSIGNED NOT NULL,
				`closure_request_id` BIGINT UNSIGNED NOT NULL,
				`check_key`          VARCHAR(50)     NOT NULL,
				`label`              VARCHAR(150)    NOT NULL,
				`result`             VARCHAR(20)     NOT NULL,
				`detail`             VARCHAR(500)    NOT NULL,
				`state`              VARCHAR(255)    NULL,
				`sort_order`         INT UNSIGNED    NOT NULL DEFAULT 0,
				`note`               VARCHAR(1000)   NULL,
				`noted_by_user_id`   BIGINT UNSIGNED NULL,
				`noted_by_name`      VARCHAR(150)    NULL,
				`version`            INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`         DATETIME        NOT NULL,
				`updated_at`         DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_closure_checks_key` (`closure_request_id`, `check_key`),
				KEY `ix_closure_checks_request` (`closure_request_id`, `firm_id`),
				CONSTRAINT `ck_closure_checks_result` CHECK (`result` IN ('clear', 'attention', 'confirm')),
				CONSTRAINT `ck_closure_checks_noted` CHECK (`note` IS NULL OR `noted_by_name` IS NOT NULL),
				CONSTRAINT `fk_closure_checks_request`
					FOREIGN KEY (`closure_request_id`, `firm_id`) REFERENCES `closure_requests` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_closure_checks_noted_by`
					FOREIGN KEY (`noted_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `matter_closure_cycles` (
				`id`                  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`             BIGINT UNSIGNED NOT NULL,
				`matter_id`           BIGINT UNSIGNED NOT NULL,
				`cycle_number`        INT UNSIGNED    NOT NULL,
				`closure_request_id`  BIGINT UNSIGNED NULL,
				`closed_on`           DATE            NOT NULL,
				`closed_by_user_id`   BIGINT UNSIGNED NULL,
				`closed_by_name`      VARCHAR(150)    NULL,
				`reopened_on`         DATE            NULL,
				`reopened_by_user_id` BIGINT UNSIGNED NULL,
				`reopened_by_name`    VARCHAR(150)    NULL,
				`reopened_reason`     VARCHAR(1000)   NULL,
				`version`             INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`          DATETIME        NOT NULL,
				`updated_at`          DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_matter_closure_cycles_number` (`matter_id`, `cycle_number`),
				KEY `ix_matter_closure_cycles_matter` (`matter_id`, `firm_id`),
				CONSTRAINT `ck_matter_closure_cycles_reopened` CHECK (
					`reopened_on` IS NULL OR ( `reopened_by_name` IS NOT NULL AND `reopened_reason` IS NOT NULL )
				),
				CONSTRAINT `fk_matter_closure_cycles_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_matter_closure_cycles_request`
					FOREIGN KEY (`closure_request_id`) REFERENCES `closure_requests` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_matter_closure_cycles_closed_by`
					FOREIGN KEY (`closed_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_matter_closure_cycles_reopened_by`
					FOREIGN KEY (`reopened_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			INSERT INTO `matter_closure_cycles` ( `firm_id`, `matter_id`, `cycle_number`, `closed_on`, `created_at`, `updated_at` )
			SELECT `firm_id`, `id`, 1, COALESCE( `closed_on`, DATE( `updated_at` ) ), UTC_TIMESTAMP(), UTC_TIMESTAMP()
			FROM `matters` WHERE `status` = 'closed'
			"
		] ) {
			queryExecute( sql, {}, options );
		}
	}

	function down( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		for ( var table in [
			"matter_closure_cycles",
			"closure_checks",
			"closure_requests",
			"instructions",
			"engagement_acceptances",
			"engagement_matters",
			"engagements"
		] ) {
			queryExecute( "DROP TABLE IF EXISTS `#table#`", {}, options );
		}
	}

}
