/**
 * Firm structure and staff (plan modules A01 and A02).
 *
 *   firm_offices            where the firm practises from
 *   departments             practice groups: Wills and Estates, Litigation...
 *   job_titles              Principal, Senior Associate, Paralegal...
 *   staff                   the people who do the work, with or without a login
 *   staff_offices           which offices a person works from (one primary)
 *   staff_departments       which departments they belong to
 *   practising_certificates a solicitor's certificates, kept as history
 *
 * **Staff are not users.** A user is someone who signs in; a staff member is
 * someone the firm records work against. A paralegal may have no login, and a
 * person who leaves keeps their staff record (and their history on matters)
 * after the login is gone. `staff.user_id` links the two when both exist.
 *
 * ## Foreign keys and deleting a firm
 *
 * Rows that belong to another firm-owned row (an office assignment, a
 * certificate) use a composite key `(x_id, firm_id) REFERENCES x (id, firm_id)`,
 * so the database refuses a link between two firms. They are `ON DELETE
 * CASCADE`, not RESTRICT: tested on MySQL 8.0, a RESTRICT key between two
 * tables that both cascade from `firms` makes deleting the firm fail, because
 * InnoDB checks the RESTRICT before it reaches the child rows. "Cannot delete
 * an office that people work from" is therefore enforced by the service.
 *
 * `staff.user_id` and `staff.job_title_id` are optional, and a composite key
 * cannot be `SET NULL` when `firm_id` is NOT NULL. They are single-column keys
 * that set NULL, and StaffService checks the user and job title belong to the
 * same firm.
 *
 * Requires MySQL 8.0.16+ (enforced CHECK).
 */
component {

	function up( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		queryExecute(
			"
			CREATE TABLE `firm_offices` (
				`id`         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`    BIGINT UNSIGNED NOT NULL,
				`name`       VARCHAR(150)    NOT NULL,
				-- Short form for references and reports: SYD, PAR.
				`code`       VARCHAR(20)     NULL,
				`street`     VARCHAR(255)    NULL,
				`suburb`     VARCHAR(100)    NULL,
				-- NSW, VIC... Free text: the firm may have an office overseas.
				`state`      VARCHAR(50)     NULL,
				`postcode`   VARCHAR(10)     NULL,
				`phone`      VARCHAR(50)     NULL,
				`email`      VARCHAR(191)    NULL,
				`is_active`  TINYINT(1)      NOT NULL DEFAULT 1,
				`version`    INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at` DATETIME        NOT NULL,
				`updated_at` DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_firm_offices_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_firm_offices_firm_name` (`firm_id`, `name`),
				UNIQUE KEY `uq_firm_offices_firm_code` (`firm_id`, `code`),
				CONSTRAINT `fk_firm_offices_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		queryExecute(
			"
			CREATE TABLE `departments` (
				`id`          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`     BIGINT UNSIGNED NOT NULL,
				`name`        VARCHAR(150)    NOT NULL,
				`description` VARCHAR(255)    NULL,
				`is_active`   TINYINT(1)      NOT NULL DEFAULT 1,
				`version`     INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`  DATETIME        NOT NULL,
				`updated_at`  DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_departments_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_departments_firm_name` (`firm_id`, `name`),
				CONSTRAINT `fk_departments_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		queryExecute(
			"
			CREATE TABLE `job_titles` (
				`id`          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`     BIGINT UNSIGNED NOT NULL,
				`name`        VARCHAR(150)    NOT NULL,
				`description` VARCHAR(255)    NULL,
				`is_active`   TINYINT(1)      NOT NULL DEFAULT 1,
				`version`     INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`  DATETIME        NOT NULL,
				`updated_at`  DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_job_titles_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_job_titles_firm_name` (`firm_id`, `name`),
				CONSTRAINT `fk_job_titles_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		/**
		 * `uq_staff_user`: one staff record per login. A user belongs to one
		 * firm, so this is also one per firm.
		 *
		 * `uq_staff_firm_initials`: initials are how many firms mark files and
		 * time ("JS/ABC"), so they must not repeat inside a firm. NULLs do not
		 * collide, so staff without initials are fine.
		 */
		queryExecute(
			"
			CREATE TABLE `staff` (
				`id`             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`        BIGINT UNSIGNED NOT NULL,
				`user_id`        BIGINT UNSIGNED NULL,
				`job_title_id`   BIGINT UNSIGNED NULL,
				`first_name`     VARCHAR(100)    NOT NULL,
				`last_name`      VARCHAR(100)    NOT NULL,
				`preferred_name` VARCHAR(100)    NULL,
				`initials`       VARCHAR(10)     NULL,
				`email`          VARCHAR(191)    NULL,
				`phone`          VARCHAR(50)     NULL,
				-- Records time and is responsible for matters, as opposed to
				-- support staff. Billing rates hang off this in Group 12.
				`is_fee_earner`  TINYINT(1)      NOT NULL DEFAULT 0,
				`status`         VARCHAR(20)     NOT NULL DEFAULT 'active',
				`started_on`     DATE            NULL,
				`ended_on`       DATE            NULL,
				`version`        INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`     DATETIME        NOT NULL,
				`updated_at`     DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_staff_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_staff_user` (`user_id`),
				UNIQUE KEY `uq_staff_firm_initials` (`firm_id`, `initials`),
				KEY `idx_staff_firm_status` (`firm_id`, `status`),
				KEY `idx_staff_job_title` (`job_title_id`),
				CONSTRAINT `ck_staff_status` CHECK (`status` IN ('active','inactive')),
				CONSTRAINT `ck_staff_dates` CHECK (`ended_on` IS NULL OR `started_on` IS NULL OR `ended_on` >= `started_on`),
				CONSTRAINT `fk_staff_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_staff_user`
					FOREIGN KEY (`user_id`) REFERENCES `users` (`id`)
					ON DELETE SET NULL,
				CONSTRAINT `fk_staff_job_title`
					FOREIGN KEY (`job_title_id`) REFERENCES `job_titles` (`id`)
					ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		/**
		 * `uq_staff_offices_primary`: at most one primary office per person,
		 * the same functional-index trick as a firm's primary domain.
		 */
		queryExecute(
			"
			CREATE TABLE `staff_offices` (
				`staff_id`   BIGINT UNSIGNED NOT NULL,
				`office_id`  BIGINT UNSIGNED NOT NULL,
				`firm_id`    BIGINT UNSIGNED NOT NULL,
				`is_primary` TINYINT(1)      NOT NULL DEFAULT 0,
				`created_at` DATETIME        NOT NULL,
				PRIMARY KEY (`staff_id`, `office_id`),
				UNIQUE KEY `uq_staff_offices_primary` (
					( CASE WHEN `is_primary` = 1 THEN `staff_id` END )
				),
				KEY `idx_staff_offices_office` (`office_id`, `firm_id`),
				KEY `idx_staff_offices_firm` (`firm_id`),
				CONSTRAINT `fk_staff_offices_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_staff_offices_staff`
					FOREIGN KEY (`staff_id`, `firm_id`) REFERENCES `staff` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_staff_offices_office`
					FOREIGN KEY (`office_id`, `firm_id`) REFERENCES `firm_offices` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		queryExecute(
			"
			CREATE TABLE `staff_departments` (
				`staff_id`      BIGINT UNSIGNED NOT NULL,
				`department_id` BIGINT UNSIGNED NOT NULL,
				`firm_id`       BIGINT UNSIGNED NOT NULL,
				`created_at`    DATETIME        NOT NULL,
				PRIMARY KEY (`staff_id`, `department_id`),
				KEY `idx_staff_departments_department` (`department_id`, `firm_id`),
				KEY `idx_staff_departments_firm` (`firm_id`),
				CONSTRAINT `fk_staff_departments_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_staff_departments_staff`
					FOREIGN KEY (`staff_id`, `firm_id`) REFERENCES `staff` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_staff_departments_department`
					FOREIGN KEY (`department_id`, `firm_id`) REFERENCES `departments` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		/**
		 * A practising certificate, one row per certificate period.
		 *
		 * History, not current state: a renewal is a new row, so the firm can
		 * show who held a certificate on the date work was done. There is no
		 * delete endpoint. `jurisdiction` and `category` are free text on
		 * purpose: the categories and conditions are the regulator's, and
		 * this system does not encode them (AGENTS.md: never invent a legal
		 * requirement).
		 */
		queryExecute(
			"
			CREATE TABLE `practising_certificates` (
				`id`                 BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`            BIGINT UNSIGNED NOT NULL,
				`staff_id`           BIGINT UNSIGNED NOT NULL,
				`jurisdiction`       VARCHAR(50)     NOT NULL,
				`category`           VARCHAR(100)    NULL,
				`certificate_number` VARCHAR(50)     NULL,
				`conditions`         TEXT            NULL,
				`valid_from`         DATE            NOT NULL,
				`valid_to`           DATE            NOT NULL,
				`version`            INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`         DATETIME        NOT NULL,
				`updated_at`         DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				KEY `idx_practising_certificates_staff` (`staff_id`, `firm_id`, `valid_to`),
				KEY `idx_practising_certificates_firm_expiry` (`firm_id`, `valid_to`),
				CONSTRAINT `ck_practising_certificates_dates` CHECK (`valid_to` >= `valid_from`),
				CONSTRAINT `fk_practising_certificates_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_practising_certificates_staff`
					FOREIGN KEY (`staff_id`, `firm_id`) REFERENCES `staff` (`id`, `firm_id`)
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
			"practising_certificates",
			"staff_departments",
			"staff_offices",
			"staff",
			"job_titles",
			"departments",
			"firm_offices"
		] ) {
			queryExecute( "DROP TABLE IF EXISTS `#table#`", {}, options );
		}
	}

}
