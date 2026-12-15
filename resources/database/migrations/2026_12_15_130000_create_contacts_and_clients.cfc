/**
 * Contacts and clients (plan modules A04 and A05).
 *
 *   contacts               every person or organisation the firm deals with
 *   contact_individuals    a person's name parts and dates (one row per individual contact)
 *   contact_organisations  an organisation's names, type, ABN and ACN (one row per organisation)
 *   contact_names          former names and aliases, so a conflict search still finds them
 *   contact_addresses      postal, residential, business...
 *   contact_emails
 *   contact_phones
 *   contact_relationships  spouse, director, trustee... between two contacts of one firm
 *   clients                a contact the firm acts for, with a client number
 *
 * **Every client is a contact, but not every contact is a client.** A
 * beneficiary, an opposing party or a real estate agent is a contact only.
 * Joint clients (spouses making mirror wills) are two contacts and two
 * clients, linked by a `spouse` relationship, never one merged record.
 *
 * **A client is never deleted.** A former client stays, with status `former`,
 * because a conflict check years later must still find them. The service
 * refuses to delete a contact who is or was a client.
 *
 * Child rows use composite keys `(contact_id, firm_id) REFERENCES contacts
 * (id, firm_id)`, so the database refuses a link between two firms. They
 * CASCADE rather than RESTRICT, for the reason in
 * `2026_12_15_110000_create_firm_structure_and_staff.cfc`.
 *
 * Not built yet (see docs/architecture/clients.md): contact_verifications
 * (identity checks) and contact_authorities (who may instruct for an
 * organisation) wait for the intake group, because what must be checked and
 * kept is a compliance question still to be confirmed with an adviser.
 *
 * Requires MySQL 8.0.16+ (enforced CHECK).
 */
component {

	function up( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		/**
		 * `display_name` is how the contact is shown ("Jane Citizen"),
		 * `sort_name` how lists are ordered ("Citizen, Jane"). Both are
		 * written by ContactService from the detail row, never by a client.
		 */
		queryExecute(
			"
			CREATE TABLE `contacts` (
				`id`           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`      BIGINT UNSIGNED NOT NULL,
				`kind`         VARCHAR(20)     NOT NULL,
				`display_name` VARCHAR(300)    NOT NULL,
				`sort_name`    VARCHAR(300)    NOT NULL,
				`status`       VARCHAR(20)     NOT NULL DEFAULT 'active',
				`notes`        TEXT            NULL,
				`version`      INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`   DATETIME        NOT NULL,
				`updated_at`   DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_contacts_id_firm` (`id`, `firm_id`),
				KEY `ix_contacts_firm_sort` (`firm_id`, `sort_name`),
				KEY `ix_contacts_firm_display` (`firm_id`, `display_name`),
				CONSTRAINT `ck_contacts_kind` CHECK (`kind` IN ('individual', 'organisation')),
				CONSTRAINT `ck_contacts_status` CHECK (`status` IN ('active', 'archived')),
				CONSTRAINT `fk_contacts_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		// Date of death matters from the first day: the estates work that
		// follows documents starts from a deceased person's contact.
		queryExecute(
			"
			CREATE TABLE `contact_individuals` (
				`contact_id`     BIGINT UNSIGNED NOT NULL,
				`firm_id`        BIGINT UNSIGNED NOT NULL,
				`title`          VARCHAR(30)     NULL,
				`given_names`    VARCHAR(150)    NULL,
				`middle_names`   VARCHAR(150)    NULL,
				`family_name`    VARCHAR(150)    NULL,
				`preferred_name` VARCHAR(100)    NULL,
				`date_of_birth`  DATE            NULL,
				`date_of_death`  DATE            NULL,
				`occupation`     VARCHAR(150)    NULL,
				`created_at`     DATETIME        NOT NULL,
				`updated_at`     DATETIME        NOT NULL,
				PRIMARY KEY (`contact_id`),
				KEY `ix_contact_individuals_contact_firm` (`contact_id`, `firm_id`),
				KEY `ix_contact_individuals_firm_family` (`firm_id`, `family_name`),
				CONSTRAINT `ck_contact_individuals_named`
					CHECK (`given_names` IS NOT NULL OR `family_name` IS NOT NULL),
				CONSTRAINT `ck_contact_individuals_dates`
					CHECK (`date_of_death` IS NULL OR `date_of_birth` IS NULL OR `date_of_death` >= `date_of_birth`),
				CONSTRAINT `fk_contact_individuals_contact`
					FOREIGN KEY (`contact_id`, `firm_id`) REFERENCES `contacts` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		// ABN and ACN are digits only, spaces removed. Not unique: a firm may
		// hold two records for one company until someone merges them.
		queryExecute(
			"
			CREATE TABLE `contact_organisations` (
				`contact_id`        BIGINT UNSIGNED NOT NULL,
				`firm_id`           BIGINT UNSIGNED NOT NULL,
				`legal_name`        VARCHAR(300)    NOT NULL,
				`trading_name`      VARCHAR(300)    NULL,
				`organisation_type` VARCHAR(30)     NOT NULL DEFAULT 'company',
				`abn`               CHAR(11)        NULL,
				`acn`               CHAR(9)         NULL,
				`created_at`        DATETIME        NOT NULL,
				`updated_at`        DATETIME        NOT NULL,
				PRIMARY KEY (`contact_id`),
				KEY `ix_contact_organisations_contact_firm` (`contact_id`, `firm_id`),
				KEY `ix_contact_organisations_firm_abn` (`firm_id`, `abn`),
				CONSTRAINT `ck_contact_organisations_type` CHECK (
					`organisation_type` IN ('company', 'trust', 'partnership', 'association', 'government', 'other')
				),
				CONSTRAINT `fk_contact_organisations_contact`
					FOREIGN KEY (`contact_id`, `firm_id`) REFERENCES `contacts` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		// `previous` rows are written by the service when a name changes;
		// `alias` rows are entered by staff ("also known as").
		queryExecute(
			"
			CREATE TABLE `contact_names` (
				`id`         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`    BIGINT UNSIGNED NOT NULL,
				`contact_id` BIGINT UNSIGNED NOT NULL,
				`kind`       VARCHAR(20)     NOT NULL,
				`name`       VARCHAR(300)    NOT NULL,
				`created_at` DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				KEY `ix_contact_names_contact` (`contact_id`, `firm_id`),
				KEY `ix_contact_names_firm_name` (`firm_id`, `name`),
				CONSTRAINT `ck_contact_names_kind` CHECK (`kind` IN ('previous', 'alias')),
				CONSTRAINT `fk_contact_names_contact`
					FOREIGN KEY (`contact_id`, `firm_id`) REFERENCES `contacts` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		queryExecute(
			"
			CREATE TABLE `contact_addresses` (
				`id`         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`    BIGINT UNSIGNED NOT NULL,
				`contact_id` BIGINT UNSIGNED NOT NULL,
				`kind`       VARCHAR(20)     NOT NULL DEFAULT 'postal',
				`line1`      VARCHAR(255)    NOT NULL,
				`line2`      VARCHAR(255)    NULL,
				`suburb`     VARCHAR(100)    NULL,
				`state`      VARCHAR(50)     NULL,
				`postcode`   VARCHAR(10)     NULL,
				`country`    VARCHAR(100)    NOT NULL DEFAULT 'Australia',
				`is_primary` TINYINT(1)      NOT NULL DEFAULT 0,
				`sort_order` INT UNSIGNED    NOT NULL DEFAULT 0,
				`created_at` DATETIME        NOT NULL,
				`updated_at` DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				KEY `ix_contact_addresses_contact` (`contact_id`, `firm_id`),
				CONSTRAINT `ck_contact_addresses_kind` CHECK (`kind` IN ('postal', 'residential', 'business', 'other')),
				CONSTRAINT `fk_contact_addresses_contact`
					FOREIGN KEY (`contact_id`, `firm_id`) REFERENCES `contacts` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		queryExecute(
			"
			CREATE TABLE `contact_emails` (
				`id`         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`    BIGINT UNSIGNED NOT NULL,
				`contact_id` BIGINT UNSIGNED NOT NULL,
				`kind`       VARCHAR(20)     NOT NULL DEFAULT 'work',
				`email`      VARCHAR(191)    NOT NULL,
				`is_primary` TINYINT(1)      NOT NULL DEFAULT 0,
				`sort_order` INT UNSIGNED    NOT NULL DEFAULT 0,
				`created_at` DATETIME        NOT NULL,
				`updated_at` DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				KEY `ix_contact_emails_contact` (`contact_id`, `firm_id`),
				KEY `ix_contact_emails_firm_email` (`firm_id`, `email`),
				CONSTRAINT `ck_contact_emails_kind` CHECK (`kind` IN ('work', 'personal', 'other')),
				CONSTRAINT `fk_contact_emails_contact`
					FOREIGN KEY (`contact_id`, `firm_id`) REFERENCES `contacts` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		queryExecute(
			"
			CREATE TABLE `contact_phones` (
				`id`         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`    BIGINT UNSIGNED NOT NULL,
				`contact_id` BIGINT UNSIGNED NOT NULL,
				`kind`       VARCHAR(20)     NOT NULL DEFAULT 'mobile',
				`number`     VARCHAR(50)     NOT NULL,
				`is_primary` TINYINT(1)      NOT NULL DEFAULT 0,
				`sort_order` INT UNSIGNED    NOT NULL DEFAULT 0,
				`created_at` DATETIME        NOT NULL,
				`updated_at` DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				KEY `ix_contact_phones_contact` (`contact_id`, `firm_id`),
				KEY `ix_contact_phones_firm_number` (`firm_id`, `number`),
				CONSTRAINT `ck_contact_phones_kind` CHECK (`kind` IN ('mobile', 'work', 'home', 'fax', 'other')),
				CONSTRAINT `fk_contact_phones_contact`
					FOREIGN KEY (`contact_id`, `firm_id`) REFERENCES `contacts` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		/**
		 * Read as "<contact> is <relationship> of <related contact>":
		 * Jane is `director` of Example Pty Ltd. The list of relationships is
		 * a label set, not a legal classification; `other` with a description
		 * covers the rest.
		 *
		 * "Not related to itself" is checked by the service: MySQL refuses a
		 * CHECK on a column that a cascading foreign key uses.
		 */
		queryExecute(
			"
			CREATE TABLE `contact_relationships` (
				`id`                 BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`            BIGINT UNSIGNED NOT NULL,
				`contact_id`         BIGINT UNSIGNED NOT NULL,
				`related_contact_id` BIGINT UNSIGNED NOT NULL,
				`relationship`       VARCHAR(30)     NOT NULL,
				`description`        VARCHAR(255)    NULL,
				`created_at`         DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_contact_relationships_firm_pair_relationship`
					(`firm_id`, `contact_id`, `related_contact_id`, `relationship`),
				KEY `ix_contact_relationships_contact` (`contact_id`, `firm_id`),
				KEY `ix_contact_relationships_related` (`related_contact_id`, `firm_id`),
				CONSTRAINT `ck_contact_relationships_kind` CHECK (`relationship` IN (
					'spouse', 'domestic_partner', 'parent', 'child', 'sibling', 'relative',
					'director', 'secretary', 'shareholder', 'partner', 'employee',
					'trustee', 'attorney', 'guardian', 'executor', 'other'
				)),
				CONSTRAINT `fk_contact_relationships_contact`
					FOREIGN KEY (`contact_id`, `firm_id`) REFERENCES `contacts` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_contact_relationships_related`
					FOREIGN KEY (`related_contact_id`, `firm_id`) REFERENCES `contacts` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		queryExecute(
			"
			CREATE TABLE `clients` (
				`id`            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`       BIGINT UNSIGNED NOT NULL,
				`contact_id`    BIGINT UNSIGNED NOT NULL,
				`client_number` VARCHAR(40)     NOT NULL,
				`status`        VARCHAR(20)     NOT NULL DEFAULT 'active',
				`opened_on`     DATE            NOT NULL,
				`closed_on`     DATE            NULL,
				`notes`         TEXT            NULL,
				`version`       INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`    DATETIME        NOT NULL,
				`updated_at`    DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_clients_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_clients_firm_contact_id` (`firm_id`, `contact_id`),
				UNIQUE KEY `uq_clients_firm_client_number` (`firm_id`, `client_number`),
				KEY `ix_clients_contact` (`contact_id`, `firm_id`),
				CONSTRAINT `ck_clients_status` CHECK (`status` IN ('active', 'former')),
				CONSTRAINT `ck_clients_dates` CHECK (`closed_on` IS NULL OR `closed_on` >= `opened_on`),
				CONSTRAINT `fk_clients_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_clients_contact`
					FOREIGN KEY (`contact_id`, `firm_id`) REFERENCES `contacts` (`id`, `firm_id`)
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
			"clients",
			"contact_relationships",
			"contact_phones",
			"contact_emails",
			"contact_addresses",
			"contact_names",
			"contact_organisations",
			"contact_individuals",
			"contacts"
		] ) {
			queryExecute( "DROP TABLE IF EXISTS `#table#`", {}, options );
		}
	}

}
