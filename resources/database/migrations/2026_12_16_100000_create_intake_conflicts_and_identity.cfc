/**
 * Intake, conflict checks and identity verification (plan modules B01, B02,
 * and the A04 tables held back from group 6).
 *
 *   enquiries                       a prospective piece of work, before anyone is a client
 *   enquiry_parties                 the people and organisations named in it, as typed
 *   consultations                   meetings held about an enquiry
 *   conflict_checks                 one search of the firm's records for an enquiry's parties
 *   conflict_matches                what that search found, kept as it was found
 *   conflict_decisions              a lawyer's decision on a check (history; the latest counts)
 *   conflict_consents               informed consent recorded where the firm acts despite a conflict
 *   contact_verifications           a verification of identity (VOI) of a contact
 *   contact_verification_documents  the documents sighted for it
 *   contact_authorities             who may give instructions for an organisation
 *
 * **Minimal data before the conflict check.** An enquiry's parties are names,
 * emails and phones as typed, not contacts: nobody's record is created until
 * the firm has decided it can act. Converting an accepted enquiry creates (or
 * reuses) the contacts and clients, once.
 *
 * **No match is not clearance.** A check with no matches still waits for a
 * lawyer's decision. Changing the parties supersedes the check, so a decision
 * always relates to the parties as they now stand.
 *
 * **Identity verification records what was done, not what is required.**
 * Which method and documents a matter needs depends on the work (an
 * e-conveyancing transaction, an AML/CTF designated service) and is set by
 * the firm's own program and the rules that apply to it. Nothing here
 * decides that. Only the last four characters of a document number are kept.
 *
 * Optional links to rows that can be deleted or deactivated (a staff member,
 * a matter type) are single-column SET NULL keys, with the firm checked in
 * the service, as for `staff.job_title_id`. Rows that belong to another
 * firm-owned row use composite CASCADE keys, as everywhere else.
 *
 * Requires MySQL 8.0.16+ (enforced CHECK).
 */
component {

	function up( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		queryExecute(
			"
			CREATE TABLE `enquiries` (
				`id`                  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`             BIGINT UNSIGNED NOT NULL,
				`received_at`         DATETIME        NOT NULL,
				`source`              VARCHAR(20)     NOT NULL DEFAULT 'phone',
				`summary`             TEXT            NULL,
				`practice_area_id`    BIGINT UNSIGNED NULL,
				`matter_type_id`      BIGINT UNSIGNED NULL,
				`assigned_staff_id`   BIGINT UNSIGNED NULL,
				-- Captured first: a limitation date or a hearing next week
				-- matters before anything else does.
				`urgent_date`         DATE            NULL,
				`urgent_note`         VARCHAR(255)    NULL,
				`status`              VARCHAR(20)     NOT NULL DEFAULT 'open',
				`outcome_reason`      VARCHAR(500)    NULL,
				`converted_at`        DATETIME        NULL,
				`version`             INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`          DATETIME        NOT NULL,
				`updated_at`          DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_enquiries_id_firm` (`id`, `firm_id`),
				KEY `ix_enquiries_firm_status` (`firm_id`, `status`, `received_at`),
				CONSTRAINT `ck_enquiries_source` CHECK (`source` IN ('phone', 'email', 'web', 'walk_in', 'referral', 'other')),
				CONSTRAINT `ck_enquiries_status` CHECK (`status` IN ('open', 'accepted', 'declined', 'withdrawn', 'converted')),
				CONSTRAINT `fk_enquiries_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_enquiries_practice_area`
					FOREIGN KEY (`practice_area_id`) REFERENCES `practice_areas` (`id`)
					ON DELETE SET NULL,
				CONSTRAINT `fk_enquiries_matter_type`
					FOREIGN KEY (`matter_type_id`) REFERENCES `matter_types` (`id`)
					ON DELETE SET NULL,
				CONSTRAINT `fk_enquiries_staff`
					FOREIGN KEY (`assigned_staff_id`) REFERENCES `staff` (`id`)
					ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		/**
		 * `role`: a prospective client, the other side, or someone else
		 * involved (a beneficiary, a guarantor). `contact_id` is set when the
		 * party is linked to an existing contact or converted into one.
		 * `client_id` is set by conversion, which is what makes converting
		 * twice harmless.
		 */
		queryExecute(
			"
			CREATE TABLE `enquiry_parties` (
				`id`                BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`           BIGINT UNSIGNED NOT NULL,
				`enquiry_id`        BIGINT UNSIGNED NOT NULL,
				`role`              VARCHAR(30)     NOT NULL,
				`kind`              VARCHAR(20)     NOT NULL DEFAULT 'individual',
				`given_names`       VARCHAR(150)    NULL,
				`family_name`       VARCHAR(150)    NULL,
				`organisation_name` VARCHAR(300)    NULL,
				`date_of_birth`     DATE            NULL,
				`email`             VARCHAR(191)    NULL,
				`phone`             VARCHAR(50)     NULL,
				`abn`               CHAR(11)        NULL,
				`contact_id`        BIGINT UNSIGNED NULL,
				`client_id`         BIGINT UNSIGNED NULL,
				`created_at`        DATETIME        NOT NULL,
				`updated_at`        DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				KEY `ix_enquiry_parties_enquiry` (`enquiry_id`, `firm_id`),
				KEY `ix_enquiry_parties_firm_family` (`firm_id`, `family_name`),
				KEY `ix_enquiry_parties_firm_org` (`firm_id`, `organisation_name`),
				CONSTRAINT `ck_enquiry_parties_role` CHECK (`role` IN ('prospective_client', 'other_party', 'related_party')),
				CONSTRAINT `ck_enquiry_parties_kind` CHECK (`kind` IN ('individual', 'organisation')),
				CONSTRAINT `fk_enquiry_parties_enquiry`
					FOREIGN KEY (`enquiry_id`, `firm_id`) REFERENCES `enquiries` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_enquiry_parties_contact`
					FOREIGN KEY (`contact_id`) REFERENCES `contacts` (`id`)
					ON DELETE SET NULL,
				CONSTRAINT `fk_enquiry_parties_client`
					FOREIGN KEY (`client_id`) REFERENCES `clients` (`id`)
					ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		queryExecute(
			"
			CREATE TABLE `consultations` (
				`id`               BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`          BIGINT UNSIGNED NOT NULL,
				`enquiry_id`       BIGINT UNSIGNED NOT NULL,
				`held_at`          DATETIME        NOT NULL,
				`duration_minutes` INT UNSIGNED    NULL,
				`staff_id`         BIGINT UNSIGNED NULL,
				`notes`            TEXT            NULL,
				`version`          INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`       DATETIME        NOT NULL,
				`updated_at`       DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				KEY `ix_consultations_enquiry` (`enquiry_id`, `firm_id`),
				CONSTRAINT `fk_consultations_enquiry`
					FOREIGN KEY (`enquiry_id`, `firm_id`) REFERENCES `enquiries` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_consultations_staff`
					FOREIGN KEY (`staff_id`) REFERENCES `staff` (`id`)
					ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		/**
		 * `status`: `awaiting_decision` until a lawyer decides, then
		 * `decided`; `superseded` when the enquiry's parties change after it
		 * ran. `searched` keeps the terms as searched (JSON), so the record
		 * shows what was looked for, not only what was found.
		 */
		queryExecute(
			"
			CREATE TABLE `conflict_checks` (
				`id`            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`       BIGINT UNSIGNED NOT NULL,
				`enquiry_id`    BIGINT UNSIGNED NOT NULL,
				`status`        VARCHAR(20)     NOT NULL DEFAULT 'awaiting_decision',
				`searched`      JSON            NOT NULL,
				`match_count`   INT UNSIGNED    NOT NULL DEFAULT 0,
				`run_by_user_id` BIGINT UNSIGNED NULL,
				`run_by_name`   VARCHAR(150)    NULL,
				`run_at`        DATETIME        NOT NULL,
				`version`       INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`    DATETIME        NOT NULL,
				`updated_at`    DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_conflict_checks_id_firm` (`id`, `firm_id`),
				KEY `ix_conflict_checks_enquiry` (`enquiry_id`, `firm_id`),
				CONSTRAINT `ck_conflict_checks_status` CHECK (`status` IN ('awaiting_decision', 'decided', 'superseded')),
				CONSTRAINT `fk_conflict_checks_enquiry`
					FOREIGN KEY (`enquiry_id`, `firm_id`) REFERENCES `enquiries` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_conflict_checks_user`
					FOREIGN KEY (`run_by_user_id`) REFERENCES `users` (`id`)
					ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		/**
		 * A snapshot: the name, reason and client standing as they were when
		 * the search ran. `contact_id` links to the record for convenience
		 * and is cleared, not cascaded, if the contact is later deleted.
		 */
		queryExecute(
			"
			CREATE TABLE `conflict_matches` (
				`id`                BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`           BIGINT UNSIGNED NOT NULL,
				`conflict_check_id` BIGINT UNSIGNED NOT NULL,
				`party_label`       VARCHAR(300)    NOT NULL,
				`party_role`        VARCHAR(30)     NOT NULL,
				`reason`            VARCHAR(30)     NOT NULL,
				`matched_name`      VARCHAR(300)    NOT NULL,
				`detail`            VARCHAR(500)    NULL,
				`contact_id`        BIGINT UNSIGNED NULL,
				`client_number`     VARCHAR(40)     NULL,
				`client_status`     VARCHAR(20)     NULL,
				`enquiry_id`        BIGINT UNSIGNED NULL,
				`created_at`        DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				KEY `ix_conflict_matches_check` (`conflict_check_id`, `firm_id`),
				CONSTRAINT `ck_conflict_matches_reason` CHECK (`reason` IN (
					'name', 'former_name', 'alias', 'similar_name', 'email', 'phone', 'abn', 'related', 'enquiry_party'
				)),
				CONSTRAINT `fk_conflict_matches_check`
					FOREIGN KEY (`conflict_check_id`, `firm_id`) REFERENCES `conflict_checks` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_conflict_matches_contact`
					FOREIGN KEY (`contact_id`) REFERENCES `contacts` (`id`)
					ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		/**
		 * Insert-only. A later decision on the same check replaces the
		 * earlier one in effect but not in the record. `decided_by_name`
		 * keeps who decided even if their login is removed.
		 */
		queryExecute(
			"
			CREATE TABLE `conflict_decisions` (
				`id`                 BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`            BIGINT UNSIGNED NOT NULL,
				`conflict_check_id`  BIGINT UNSIGNED NOT NULL,
				`outcome`            VARCHAR(30)     NOT NULL,
				`reasons`            TEXT            NOT NULL,
				`decided_by_user_id` BIGINT UNSIGNED NULL,
				`decided_by_name`    VARCHAR(150)    NOT NULL,
				`decided_at`         DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				KEY `ix_conflict_decisions_check` (`conflict_check_id`, `firm_id`),
				CONSTRAINT `ck_conflict_decisions_outcome` CHECK (`outcome` IN (
					'no_conflict', 'act_with_consent', 'cannot_act'
				)),
				CONSTRAINT `fk_conflict_decisions_check`
					FOREIGN KEY (`conflict_check_id`, `firm_id`) REFERENCES `conflict_checks` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_conflict_decisions_user`
					FOREIGN KEY (`decided_by_user_id`) REFERENCES `users` (`id`)
					ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		queryExecute(
			"
			CREATE TABLE `conflict_consents` (
				`id`                BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`           BIGINT UNSIGNED NOT NULL,
				`conflict_check_id` BIGINT UNSIGNED NOT NULL,
				`given_by`          VARCHAR(300)    NOT NULL,
				`given_on`          DATE            NOT NULL,
				`method`            VARCHAR(20)     NOT NULL,
				`reference`         VARCHAR(255)    NULL,
				`notes`             TEXT            NULL,
				`recorded_by_name`  VARCHAR(150)    NOT NULL,
				`created_at`        DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				KEY `ix_conflict_consents_check` (`conflict_check_id`, `firm_id`),
				CONSTRAINT `ck_conflict_consents_method` CHECK (`method` IN ('written', 'email', 'signed_form', 'other')),
				CONSTRAINT `fk_conflict_consents_check`
					FOREIGN KEY (`conflict_check_id`, `firm_id`) REFERENCES `conflict_checks` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		/**
		 * One verification event. `standard` names what the firm verified
		 * against, in its own words ("ARNECC VOI Standard", "our AML/CTF
		 * program, part B"). `review_on` is when the firm wants to look at it
		 * again; nothing here says when that must be.
		 */
		queryExecute(
			"
			CREATE TABLE `contact_verifications` (
				`id`               BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`          BIGINT UNSIGNED NOT NULL,
				`contact_id`       BIGINT UNSIGNED NOT NULL,
				`verified_on`      DATE            NOT NULL,
				`method`           VARCHAR(30)     NOT NULL,
				`standard`         VARCHAR(150)    NULL,
				`outcome`          VARCHAR(20)     NOT NULL,
				`provider`         VARCHAR(150)    NULL,
				`verified_by_name` VARCHAR(150)    NOT NULL,
				`staff_id`         BIGINT UNSIGNED NULL,
				`review_on`        DATE            NULL,
				`notes`            TEXT            NULL,
				`created_at`       DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_contact_verifications_id_firm` (`id`, `firm_id`),
				KEY `ix_contact_verifications_contact` (`contact_id`, `firm_id`),
				CONSTRAINT `ck_contact_verifications_method` CHECK (`method` IN (
					'in_person', 'video', 'digital_id', 'identity_agent', 'other'
				)),
				CONSTRAINT `ck_contact_verifications_outcome` CHECK (`outcome` IN ('verified', 'not_verified', 'referred')),
				CONSTRAINT `fk_contact_verifications_contact`
					FOREIGN KEY (`contact_id`, `firm_id`) REFERENCES `contacts` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_contact_verifications_staff`
					FOREIGN KEY (`staff_id`) REFERENCES `staff` (`id`)
					ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		queryExecute(
			"
			CREATE TABLE `contact_verification_documents` (
				`id`              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`         BIGINT UNSIGNED NOT NULL,
				`verification_id` BIGINT UNSIGNED NOT NULL,
				`document_type`   VARCHAR(30)     NOT NULL,
				`issuer`          VARCHAR(100)    NULL,
				`number_last4`    VARCHAR(4)      NULL,
				`expires_on`      DATE            NULL,
				`created_at`      DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				KEY `ix_contact_verification_documents_verification` (`verification_id`, `firm_id`),
				CONSTRAINT `ck_contact_verification_documents_type` CHECK (`document_type` IN (
					'passport', 'drivers_licence', 'birth_certificate', 'citizenship_certificate',
					'medicare_card', 'proof_of_age_card', 'immicard', 'company_search', 'trust_deed', 'other'
				)),
				CONSTRAINT `fk_contact_verification_documents_verification`
					FOREIGN KEY (`verification_id`, `firm_id`) REFERENCES `contact_verifications` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		/**
		 * Who may give the firm instructions for an organisation: a director,
		 * an authorised officer, an attorney. `evidence` says what showed it.
		 */
		queryExecute(
			"
			CREATE TABLE `contact_authorities` (
				`id`                      BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`                 BIGINT UNSIGNED NOT NULL,
				`organisation_contact_id` BIGINT UNSIGNED NOT NULL,
				`person_contact_id`       BIGINT UNSIGNED NOT NULL,
				`authority_type`          VARCHAR(30)     NOT NULL,
				`evidence`                VARCHAR(500)    NULL,
				`valid_from`              DATE            NULL,
				`valid_to`                DATE            NULL,
				`created_at`              DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_contact_authorities_firm_org_person_type`
					(`firm_id`, `organisation_contact_id`, `person_contact_id`, `authority_type`),
				KEY `ix_contact_authorities_org` (`organisation_contact_id`, `firm_id`),
				KEY `ix_contact_authorities_person` (`person_contact_id`, `firm_id`),
				CONSTRAINT `ck_contact_authorities_type` CHECK (`authority_type` IN (
					'director', 'secretary', 'authorised_officer', 'attorney', 'trustee', 'partner', 'other'
				)),
				CONSTRAINT `ck_contact_authorities_dates` CHECK (`valid_to` IS NULL OR `valid_from` IS NULL OR `valid_to` >= `valid_from`),
				CONSTRAINT `fk_contact_authorities_org`
					FOREIGN KEY (`organisation_contact_id`, `firm_id`) REFERENCES `contacts` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_contact_authorities_person`
					FOREIGN KEY (`person_contact_id`, `firm_id`) REFERENCES `contacts` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);
	}

	function down( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		for ( var table in [
			"contact_authorities",
			"contact_verification_documents",
			"contact_verifications",
			"conflict_consents",
			"conflict_decisions",
			"conflict_matches",
			"conflict_checks",
			"consultations",
			"enquiry_parties",
			"enquiries"
		] ) {
			queryExecute( "DROP TABLE IF EXISTS `#table#`", {}, options );
		}
	}

}
