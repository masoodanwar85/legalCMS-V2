/**
 * Calendar, legal deadlines and court proceedings (plan modules B07 and B11).
 *
 *   calendar_events          appointments and meetings, for a matter or the firm
 *   deadlines                court, statutory and other legal deadlines of a matter
 *   deadline_revisions       every date a deadline has had, and why it changed
 *   proceedings              a court case; separate from the matter (a matter may have several)
 *   matter_proceedings       which matters a proceeding belongs to
 *   proceeding_participants  the parties to a proceeding and who represents them
 *   hearings                 listings; an adjournment adds a new listing and keeps the old one
 *   court_orders             orders made in a proceeding
 *   court_order_obligations  what an order requires, with its source page, verified before use
 *   document_filings         documents filed with the court
 *   document_services        documents served on other parties
 *
 * **Legal dates are local.** A deadline or a hearing is a date (and maybe a
 * time) in a named time zone, because that is how a court sets it: stored as
 * a `DATE`, a 24-hour `HH:MM` time (`CHAR(5)`, empty for "any time that
 * day") and an IANA zone such as `Australia/Sydney`, never converted.
 *
 * **Nothing here calculates a legal deadline.** A person enters the date and
 * its source (an order, a rule, an Act, a contract), and a second person
 * verifies it against that source. Changing a date writes a revision with a
 * reason and clears the verification; the original date is kept.
 *
 * **An adjournment never moves a deadline.** It marks the hearing adjourned
 * and lists a new one; deadlines change only by their own revision.
 *
 * Child rows use composite `(x_id, firm_id)` CASCADE keys, so a row can never
 * point into another firm. Optional links (staff, jurisdiction, contacts, an
 * order's hearing, the deadline made from an obligation) are single-column
 * SET NULL keys checked by the service. A calendar event's or deadline's
 * matter is a composite key, so it can only ever be this firm's matter.
 *
 * Requires MySQL 8.0.16+ (enforced CHECK).
 */
component {

	function up( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		for ( var sql in [
			"
			CREATE TABLE `calendar_events` (
				`id`           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`      BIGINT UNSIGNED NOT NULL,
				`matter_id`    BIGINT UNSIGNED NULL,
				`staff_id`     BIGINT UNSIGNED NULL,
				`kind`         VARCHAR(20)     NOT NULL DEFAULT 'appointment',
				`title`        VARCHAR(255)    NOT NULL,
				`description`  TEXT            NULL,
				`location`     VARCHAR(255)    NULL,
				`starts_on`    DATE            NOT NULL,
				`starts_time`  CHAR(5)         NULL,
				`ends_on`      DATE            NULL,
				`ends_time`    CHAR(5)         NULL,
				`timezone`     VARCHAR(40)     NOT NULL DEFAULT 'Australia/Sydney',
				`version`      INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`   DATETIME        NOT NULL,
				`updated_at`   DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_calendar_events_id_firm` (`id`, `firm_id`),
				KEY `ix_calendar_events_firm_day` (`firm_id`, `starts_on`),
				KEY `ix_calendar_events_matter` (`matter_id`, `firm_id`),
				KEY `ix_calendar_events_staff` (`staff_id`),
				CONSTRAINT `ck_calendar_events_kind` CHECK (`kind` IN ('appointment', 'meeting', 'conference', 'other')),
				CONSTRAINT `fk_calendar_events_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_calendar_events_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_calendar_events_staff`
					FOREIGN KEY (`staff_id`) REFERENCES `staff` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `proceedings` (
				`id`              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`         BIGINT UNSIGNED NOT NULL,
				`title`           VARCHAR(255)    NOT NULL,
				`court_name`      VARCHAR(150)    NOT NULL,
				`registry`        VARCHAR(100)    NULL,
				`division`        VARCHAR(100)    NULL,
				`file_number`     VARCHAR(60)     NULL,
				`jurisdiction_id` BIGINT UNSIGNED NULL,
				`status`          VARCHAR(20)     NOT NULL DEFAULT 'active',
				`commenced_on`    DATE            NULL,
				`concluded_on`    DATE            NULL,
				`notes`           TEXT            NULL,
				`version`         INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`      DATETIME        NOT NULL,
				`updated_at`      DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_proceedings_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_proceedings_file_number` (`firm_id`, `court_name`, `file_number`),
				KEY `ix_proceedings_jurisdiction` (`jurisdiction_id`),
				CONSTRAINT `ck_proceedings_status` CHECK (`status` IN ('active', 'stayed', 'concluded', 'discontinued')),
				CONSTRAINT `fk_proceedings_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_proceedings_jurisdiction`
					FOREIGN KEY (`jurisdiction_id`) REFERENCES `jurisdictions` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `matter_proceedings` (
				`id`            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`       BIGINT UNSIGNED NOT NULL,
				`matter_id`     BIGINT UNSIGNED NOT NULL,
				`proceeding_id` BIGINT UNSIGNED NOT NULL,
				`note`          VARCHAR(255)    NULL,
				`created_at`    DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_matter_proceedings_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_matter_proceedings_pair` (`firm_id`, `matter_id`, `proceeding_id`),
				KEY `ix_matter_proceedings_matter` (`matter_id`, `firm_id`),
				KEY `ix_matter_proceedings_proceeding` (`proceeding_id`, `firm_id`),
				CONSTRAINT `fk_matter_proceedings_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_matter_proceedings_proceeding`
					FOREIGN KEY (`proceeding_id`, `firm_id`) REFERENCES `proceedings` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `proceeding_participants` (
				`id`                   BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`              BIGINT UNSIGNED NOT NULL,
				`proceeding_id`        BIGINT UNSIGNED NOT NULL,
				`contact_id`           BIGINT UNSIGNED NOT NULL,
				`role`                 VARCHAR(30)     NOT NULL,
				`represented_by_id`    BIGINT UNSIGNED NULL,
				`is_our_client`        TINYINT(1)      NOT NULL DEFAULT 0,
				`sort_order`           INT             NOT NULL DEFAULT 0,
				`created_at`           DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_proceeding_participants_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_proceeding_participants_role` (`firm_id`, `proceeding_id`, `contact_id`, `role`),
				KEY `ix_proceeding_participants_proceeding` (`proceeding_id`, `firm_id`),
				KEY `ix_proceeding_participants_contact` (`contact_id`, `firm_id`),
				KEY `ix_proceeding_participants_rep` (`represented_by_id`),
				CONSTRAINT `ck_proceeding_participants_role` CHECK (`role` IN (
					'plaintiff', 'defendant', 'applicant', 'respondent', 'appellant', 'cross_claimant',
					'cross_defendant', 'third_party', 'intervener', 'interested_party', 'other'
				)),
				CONSTRAINT `fk_proceeding_participants_proceeding`
					FOREIGN KEY (`proceeding_id`, `firm_id`) REFERENCES `proceedings` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_proceeding_participants_contact`
					FOREIGN KEY (`contact_id`, `firm_id`) REFERENCES `contacts` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_proceeding_participants_rep`
					FOREIGN KEY (`represented_by_id`) REFERENCES `contacts` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `hearings` (
				`id`                        BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`                   BIGINT UNSIGNED NOT NULL,
				`proceeding_id`             BIGINT UNSIGNED NOT NULL,
				`kind`                      VARCHAR(30)     NOT NULL DEFAULT 'directions',
				`listed_on`                 DATE            NOT NULL,
				`listed_time`               CHAR(5)         NULL,
				`timezone`                  VARCHAR(40)     NOT NULL DEFAULT 'Australia/Sydney',
				`location`                  VARCHAR(255)    NULL,
				`judicial_officer`          VARCHAR(150)    NULL,
				`appearing_staff_id`        BIGINT UNSIGNED NULL,
				`status`                    VARCHAR(20)     NOT NULL DEFAULT 'listed',
				`adjourned_from_hearing_id` BIGINT UNSIGNED NULL,
				`adjournment_reason`        VARCHAR(1000)   NULL,
				`outcome`                   TEXT            NULL,
				`version`                   INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`                DATETIME        NOT NULL,
				`updated_at`                DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_hearings_id_firm` (`id`, `firm_id`),
				KEY `ix_hearings_proceeding` (`proceeding_id`, `firm_id`),
				KEY `ix_hearings_firm_day` (`firm_id`, `listed_on`),
				KEY `ix_hearings_from` (`adjourned_from_hearing_id`, `firm_id`),
				KEY `ix_hearings_staff` (`appearing_staff_id`),
				CONSTRAINT `ck_hearings_kind` CHECK (`kind` IN (
					'directions', 'mention', 'callover', 'interlocutory', 'conference', 'mediation',
					'pre_trial', 'final_hearing', 'judgment', 'appeal', 'other'
				)),
				CONSTRAINT `ck_hearings_status` CHECK (`status` IN ('listed', 'adjourned', 'vacated', 'heard')),
				CONSTRAINT `fk_hearings_proceeding`
					FOREIGN KEY (`proceeding_id`, `firm_id`) REFERENCES `proceedings` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_hearings_from`
					FOREIGN KEY (`adjourned_from_hearing_id`, `firm_id`) REFERENCES `hearings` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_hearings_staff`
					FOREIGN KEY (`appearing_staff_id`) REFERENCES `staff` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `court_orders` (
				`id`               BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`          BIGINT UNSIGNED NOT NULL,
				`proceeding_id`    BIGINT UNSIGNED NOT NULL,
				`hearing_id`       BIGINT UNSIGNED NULL,
				`made_on`          DATE            NOT NULL,
				`judicial_officer` VARCHAR(150)    NULL,
				`kind`             VARCHAR(20)     NOT NULL DEFAULT 'interlocutory',
				`summary`          VARCHAR(255)    NOT NULL,
				`order_text`       MEDIUMTEXT      NULL,
				`source_reference` VARCHAR(255)    NULL,
				`version`          INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`       DATETIME        NOT NULL,
				`updated_at`       DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_court_orders_id_firm` (`id`, `firm_id`),
				KEY `ix_court_orders_proceeding` (`proceeding_id`, `firm_id`),
				KEY `ix_court_orders_hearing` (`hearing_id`),
				CONSTRAINT `ck_court_orders_kind` CHECK (`kind` IN ('interlocutory', 'consent', 'final', 'other')),
				CONSTRAINT `fk_court_orders_proceeding`
					FOREIGN KEY (`proceeding_id`, `firm_id`) REFERENCES `proceedings` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_court_orders_hearing`
					FOREIGN KEY (`hearing_id`) REFERENCES `hearings` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `deadlines` (
				`id`                    BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`               BIGINT UNSIGNED NOT NULL,
				`matter_id`             BIGINT UNSIGNED NOT NULL,
				`proceeding_id`         BIGINT UNSIGNED NULL,
				`kind`                  VARCHAR(20)     NOT NULL,
				`title`                 VARCHAR(255)    NOT NULL,
				`description`           TEXT            NULL,
				`due_on`                DATE            NOT NULL,
				`due_time`              CHAR(5)         NULL,
				`timezone`              VARCHAR(40)     NOT NULL DEFAULT 'Australia/Sydney',
				`original_due_on`       DATE            NOT NULL,
				`source_type`           VARCHAR(20)     NOT NULL,
				`source_reference`      VARCHAR(255)    NOT NULL,
				`remind_days_before`    INT UNSIGNED    NULL,
				`responsible_staff_id`  BIGINT UNSIGNED NULL,
				`status`                VARCHAR(20)     NOT NULL DEFAULT 'open',
				`date_set_by_user_id`   BIGINT UNSIGNED NULL,
				`verified_by_user_id`   BIGINT UNSIGNED NULL,
				`verified_by`           VARCHAR(150)    NULL,
				`verified_at`           DATETIME        NULL,
				`completed_at`          DATETIME        NULL,
				`completed_by`          VARCHAR(150)    NULL,
				`closed_reason`         VARCHAR(1000)   NULL,
				`version`               INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`            DATETIME        NOT NULL,
				`updated_at`            DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_deadlines_id_firm` (`id`, `firm_id`),
				KEY `ix_deadlines_firm_day` (`firm_id`, `status`, `due_on`),
				KEY `ix_deadlines_matter` (`matter_id`, `firm_id`),
				KEY `ix_deadlines_proceeding` (`proceeding_id`, `firm_id`),
				KEY `ix_deadlines_staff` (`responsible_staff_id`),
				CONSTRAINT `ck_deadlines_kind` CHECK (`kind` IN ('court', 'statutory', 'limitation', 'contractual', 'other')),
				CONSTRAINT `ck_deadlines_source` CHECK (`source_type` IN (
					'court_order', 'court_rules', 'legislation', 'contract', 'correspondence', 'other'
				)),
				CONSTRAINT `ck_deadlines_status` CHECK (`status` IN ('open', 'met', 'vacated')),
				CONSTRAINT `fk_deadlines_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_deadlines_proceeding`
					FOREIGN KEY (`proceeding_id`, `firm_id`) REFERENCES `proceedings` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_deadlines_staff`
					FOREIGN KEY (`responsible_staff_id`) REFERENCES `staff` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `deadline_revisions` (
				`id`                  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`             BIGINT UNSIGNED NOT NULL,
				`deadline_id`         BIGINT UNSIGNED NOT NULL,
				`previous_due_on`     DATE            NULL,
				`previous_due_time`   CHAR(5)         NULL,
				`previous_timezone`   VARCHAR(40)     NULL,
				`new_due_on`          DATE            NOT NULL,
				`new_due_time`        CHAR(5)         NULL,
				`timezone`            VARCHAR(40)     NOT NULL,
				`reason`              VARCHAR(1000)   NOT NULL,
				`previous_source`     VARCHAR(255)    NULL,
				`source_reference`    VARCHAR(255)    NULL,
				`changed_by_user_id`  BIGINT UNSIGNED NULL,
				`changed_by`          VARCHAR(150)    NOT NULL,
				`created_at`          DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_deadline_revisions_id_firm` (`id`, `firm_id`),
				KEY `ix_deadline_revisions_deadline` (`deadline_id`, `firm_id`),
				CONSTRAINT `fk_deadline_revisions_deadline`
					FOREIGN KEY (`deadline_id`, `firm_id`) REFERENCES `deadlines` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `court_order_obligations` (
				`id`                  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`             BIGINT UNSIGNED NOT NULL,
				`court_order_id`      BIGINT UNSIGNED NOT NULL,
				`description`         VARCHAR(1000)   NOT NULL,
				`page_reference`      VARCHAR(60)     NOT NULL,
				`obliged_party`       VARCHAR(20)     NOT NULL DEFAULT 'us',
				`due_on`              DATE            NULL,
				`due_time`            CHAR(5)         NULL,
				`timezone`            VARCHAR(40)     NOT NULL DEFAULT 'Australia/Sydney',
				`recorded_by_user_id` BIGINT UNSIGNED NULL,
				`verified_by_user_id` BIGINT UNSIGNED NULL,
				`verified_by`         VARCHAR(150)    NULL,
				`verified_at`         DATETIME        NULL,
				`deadline_id`         BIGINT UNSIGNED NULL,
				`sort_order`          INT             NOT NULL DEFAULT 0,
				`version`             INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`          DATETIME        NOT NULL,
				`updated_at`          DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_court_order_obligations_id_firm` (`id`, `firm_id`),
				KEY `ix_court_order_obligations_order` (`court_order_id`, `firm_id`),
				KEY `ix_court_order_obligations_deadline` (`deadline_id`),
				CONSTRAINT `ck_court_order_obligations_party` CHECK (`obliged_party` IN ('us', 'other_side', 'all_parties', 'court', 'other')),
				CONSTRAINT `fk_court_order_obligations_order`
					FOREIGN KEY (`court_order_id`, `firm_id`) REFERENCES `court_orders` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_court_order_obligations_deadline`
					FOREIGN KEY (`deadline_id`) REFERENCES `deadlines` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `document_filings` (
				`id`              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`         BIGINT UNSIGNED NOT NULL,
				`proceeding_id`   BIGINT UNSIGNED NOT NULL,
				`document_title`  VARCHAR(255)    NOT NULL,
				`filed_by`        VARCHAR(20)     NOT NULL DEFAULT 'us',
				`method`          VARCHAR(20)     NOT NULL DEFAULT 'online',
				`status`          VARCHAR(20)     NOT NULL DEFAULT 'prepared',
				`lodged_on`       DATE            NULL,
				`accepted_on`     DATE            NULL,
				`court_reference` VARCHAR(100)    NULL,
				`notes`           VARCHAR(1000)   NULL,
				`version`         INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`      DATETIME        NOT NULL,
				`updated_at`      DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_document_filings_id_firm` (`id`, `firm_id`),
				KEY `ix_document_filings_proceeding` (`proceeding_id`, `firm_id`),
				CONSTRAINT `ck_document_filings_by` CHECK (`filed_by` IN ('us', 'other_side', 'other')),
				CONSTRAINT `ck_document_filings_method` CHECK (`method` IN ('online', 'registry', 'post', 'other')),
				CONSTRAINT `ck_document_filings_status` CHECK (`status` IN ('prepared', 'lodged', 'accepted', 'rejected')),
				CONSTRAINT `fk_document_filings_proceeding`
					FOREIGN KEY (`proceeding_id`, `firm_id`) REFERENCES `proceedings` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `document_services` (
				`id`                BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`           BIGINT UNSIGNED NOT NULL,
				`proceeding_id`     BIGINT UNSIGNED NOT NULL,
				`filing_id`         BIGINT UNSIGNED NULL,
				`document_title`    VARCHAR(255)    NOT NULL,
				`served_on_id`      BIGINT UNSIGNED NULL,
				`served_on_name`    VARCHAR(255)    NOT NULL,
				`method`            VARCHAR(20)     NOT NULL,
				`served_on`         DATE            NOT NULL,
				`served_time`       CHAR(5)         NULL,
				`served_by`         VARCHAR(150)    NULL,
				`proof_of_service`  VARCHAR(255)    NULL,
				`notes`             VARCHAR(1000)   NULL,
				`version`           INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`        DATETIME        NOT NULL,
				`updated_at`        DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_document_services_id_firm` (`id`, `firm_id`),
				KEY `ix_document_services_proceeding` (`proceeding_id`, `firm_id`),
				KEY `ix_document_services_filing` (`filing_id`),
				KEY `ix_document_services_contact` (`served_on_id`),
				CONSTRAINT `ck_document_services_method` CHECK (`method` IN (
					'personal', 'post', 'email', 'online', 'solicitor', 'substituted', 'other'
				)),
				CONSTRAINT `fk_document_services_proceeding`
					FOREIGN KEY (`proceeding_id`, `firm_id`) REFERENCES `proceedings` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_document_services_filing`
					FOREIGN KEY (`filing_id`) REFERENCES `document_filings` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_document_services_contact`
					FOREIGN KEY (`served_on_id`) REFERENCES `contacts` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			"
		] ) {
			queryExecute( sql, {}, options );
		}
	}

	function down( schema, qb ){
		for ( var table in [
			"document_services",
			"document_filings",
			"court_order_obligations",
			"deadline_revisions",
			"deadlines",
			"court_orders",
			"hearings",
			"proceeding_participants",
			"matter_proceedings",
			"proceedings",
			"calendar_events"
		] ) {
			queryExecute( "DROP TABLE IF EXISTS `#table#`", {}, arguments.schema.getDefaultOptions() );
		}
	}

}
