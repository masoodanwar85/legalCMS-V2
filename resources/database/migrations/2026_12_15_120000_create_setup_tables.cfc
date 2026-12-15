/**
 * Setup data (plan module A06): what a matter will be classified and numbered by.
 *
 *   jurisdictions     the Commonwealth, states and territories. Shared by every
 *                     firm, seeded here, read-only through the API.
 *   practice_areas    the firm's broad areas: Wills and Estates, Property...
 *   matter_types      a specific service in an area: Will, Probate application...
 *   matter_subtypes   an optional refinement of a type
 *   number_sequences  the firm's counters for matter and client numbers
 *
 * Practice area, type and subtype are classification only. Workflow,
 * templates and the roles a matter type needs come with their own groups, and
 * `matter_type_jurisdictions` waits for the matters group that will use it.
 *
 * ## Foreign keys
 *
 * A type belongs to an area and a subtype to a type through composite keys
 * `(x_id, firm_id) REFERENCES x (id, firm_id)`, so the database refuses a link
 * between two firms. They CASCADE rather than RESTRICT for the reason given in
 * `2026_12_15_110000_create_firm_structure_and_staff.cfc`: a RESTRICT key
 * between two firm-owned tables stops the firm itself being deleted. "Cannot
 * delete an area that still has types" is enforced by SetupService.
 *
 * ## Numbering
 *
 * One row per firm and sequence key. SetupService allocates a number by
 * locking the row (`SELECT ... FOR UPDATE`) and incrementing `next_value` in
 * the same transaction, so two concurrent requests never get the same number.
 * Every allocation also bumps `version`, so an admin editing the prefix while
 * numbers are being issued gets a stale-edit refusal rather than a silent
 * overwrite of `next_value`.
 *
 * Requires MySQL 8.0.16+ (enforced CHECK).
 */
component {

	function up( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		queryExecute(
			"
			CREATE TABLE `jurisdictions` (
				`id`         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				-- CTH, NSW, VIC... Stable: other tables and the API refer to it.
				`code`       VARCHAR(10)     NOT NULL,
				`name`       VARCHAR(100)    NOT NULL,
				`kind`       VARCHAR(20)     NOT NULL,
				`sort_order` INT UNSIGNED    NOT NULL DEFAULT 0,
				`is_active`  TINYINT(1)      NOT NULL DEFAULT 1,
				`created_at` DATETIME        NOT NULL,
				`updated_at` DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_jurisdictions_code` (`code`),
				CONSTRAINT `ck_jurisdictions_kind` CHECK (`kind` IN ('federal', 'state', 'territory'))
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		var stamp = now();
		var rows  = [
			[ "CTH", "Commonwealth", "federal", 10 ],
			[ "NSW", "New South Wales", "state", 20 ],
			[ "VIC", "Victoria", "state", 30 ],
			[ "QLD", "Queensland", "state", 40 ],
			[ "WA", "Western Australia", "state", 50 ],
			[ "SA", "South Australia", "state", 60 ],
			[ "TAS", "Tasmania", "state", 70 ],
			[ "ACT", "Australian Capital Territory", "territory", 80 ],
			[ "NT", "Northern Territory", "territory", 90 ]
		];

		for ( var row in rows ) {
			queryExecute(
				"
				INSERT INTO `jurisdictions` ( `code`, `name`, `kind`, `sort_order`, `created_at`, `updated_at` )
				VALUES ( :code, :name, :kind, :sortOrder, :createdAt, :updatedAt )
				",
				{
					code      : { value : row[ 1 ], cfsqltype : "cf_sql_varchar" },
					name      : { value : row[ 2 ], cfsqltype : "cf_sql_varchar" },
					kind      : { value : row[ 3 ], cfsqltype : "cf_sql_varchar" },
					sortOrder : { value : row[ 4 ], cfsqltype : "cf_sql_integer" },
					createdAt : { value : stamp, cfsqltype : "cf_sql_timestamp" },
					updatedAt : { value : stamp, cfsqltype : "cf_sql_timestamp" }
				},
				options
			);
		}

		queryExecute(
			"
			CREATE TABLE `practice_areas` (
				`id`          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`     BIGINT UNSIGNED NOT NULL,
				`name`        VARCHAR(150)    NOT NULL,
				`code`        VARCHAR(20)     NULL,
				`description` VARCHAR(255)    NULL,
				`is_active`   TINYINT(1)      NOT NULL DEFAULT 1,
				`version`     INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`  DATETIME        NOT NULL,
				`updated_at`  DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_practice_areas_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_practice_areas_firm_name` (`firm_id`, `name`),
				UNIQUE KEY `uq_practice_areas_firm_code` (`firm_id`, `code`),
				CONSTRAINT `fk_practice_areas_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		// A name repeats only across areas ("Appeal" in Litigation and in
		// Family); a code is a firm-wide short form, so it does not repeat at all.
		queryExecute(
			"
			CREATE TABLE `matter_types` (
				`id`               BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`          BIGINT UNSIGNED NOT NULL,
				`practice_area_id` BIGINT UNSIGNED NOT NULL,
				`name`             VARCHAR(150)    NOT NULL,
				`code`             VARCHAR(20)     NULL,
				`description`      VARCHAR(255)    NULL,
				`is_active`        TINYINT(1)      NOT NULL DEFAULT 1,
				`version`          INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`       DATETIME        NOT NULL,
				`updated_at`       DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_matter_types_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_matter_types_firm_area_name` (`firm_id`, `practice_area_id`, `name`),
				UNIQUE KEY `uq_matter_types_firm_code` (`firm_id`, `code`),
				KEY `ix_matter_types_area` (`practice_area_id`, `firm_id`),
				CONSTRAINT `fk_matter_types_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_matter_types_area`
					FOREIGN KEY (`practice_area_id`, `firm_id`) REFERENCES `practice_areas` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		queryExecute(
			"
			CREATE TABLE `matter_subtypes` (
				`id`             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`        BIGINT UNSIGNED NOT NULL,
				`matter_type_id` BIGINT UNSIGNED NOT NULL,
				`name`           VARCHAR(150)    NOT NULL,
				`code`           VARCHAR(20)     NULL,
				`description`    VARCHAR(255)    NULL,
				`is_active`      TINYINT(1)      NOT NULL DEFAULT 1,
				`version`        INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`     DATETIME        NOT NULL,
				`updated_at`     DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_matter_subtypes_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_matter_subtypes_firm_type_name` (`firm_id`, `matter_type_id`, `name`),
				UNIQUE KEY `uq_matter_subtypes_firm_code` (`firm_id`, `code`),
				KEY `ix_matter_subtypes_type` (`matter_type_id`, `firm_id`),
				CONSTRAINT `fk_matter_subtypes_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_matter_subtypes_type`
					FOREIGN KEY (`matter_type_id`, `firm_id`) REFERENCES `matter_types` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		/**
		 * `sequence_key` is one of SetupService's known keys (matter, client).
		 * The number issued is `prefix` followed by the value, zero-padded to
		 * `padding` digits: prefix "M", padding 5, value 42 -> M00042.
		 */
		queryExecute(
			"
			CREATE TABLE `number_sequences` (
				`id`           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`      BIGINT UNSIGNED NOT NULL,
				`sequence_key` VARCHAR(50)     NOT NULL,
				`prefix`       VARCHAR(20)     NULL,
				`padding`      TINYINT UNSIGNED NOT NULL DEFAULT 5,
				`next_value`   BIGINT UNSIGNED NOT NULL DEFAULT 1,
				`version`      INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`   DATETIME        NOT NULL,
				`updated_at`   DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_number_sequences_firm_key` (`firm_id`, `sequence_key`),
				CONSTRAINT `ck_number_sequences_padding` CHECK (`padding` BETWEEN 1 AND 12),
				CONSTRAINT `ck_number_sequences_next` CHECK (`next_value` >= 1),
				CONSTRAINT `fk_number_sequences_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);
	}

	function down( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		for ( var table in [ "number_sequences", "matter_subtypes", "matter_types", "practice_areas", "jurisdictions" ] ) {
			queryExecute( "DROP TABLE IF EXISTS `#table#`", {}, options );
		}
	}

}
