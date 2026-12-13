/**
 * Group 2: multi-tenancy foundation: firms, firm_domains, firm_settings.
 *
 * Written as explicit DDL rather than through qb's SchemaBuilder because the
 * requirements here are MySQL-specific and worth stating outright: the storage
 * engine, the character set and collation, the foreign keys, and the functional
 * unique index that keeps exactly one primary domain per firm. The schema
 * builder's MySQL grammar emits none of those, so it would silently leave them
 * to server defaults. This project targets MySQL only, so the trade-off costs
 * us nothing.
 *
 * Requires MySQL 8.0.13+ (functional index) and 8.0.16+ (enforced CHECK).
 */
component {

	function up( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		/**
		 * A law firm: the tenant.
		 *
		 * Only the columns tenancy needs. Contact details, billing defaults,
		 * branding and plan all belong to later groups and to `firm_settings`; adding
		 * them now would mean guessing at shapes we cannot yet verify.
		 */
		queryExecute(
			"
			CREATE TABLE `firms` (
				`id`         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`name`       VARCHAR(150)    NOT NULL,
				`slug`       VARCHAR(100)    NOT NULL,
				`status`     VARCHAR(20)     NOT NULL DEFAULT 'active',
				`timezone`   VARCHAR(64)     NOT NULL DEFAULT 'UTC',
				`locale`     VARCHAR(20)     NOT NULL DEFAULT 'en_US',
				`created_at` DATETIME        NOT NULL,
				`updated_at` DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_firms_slug` (`slug`),
				KEY `idx_firms_status` (`status`),
				CONSTRAINT `ck_firms_status` CHECK (`status` IN ('active','inactive'))
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		/**
		 * The hostnames that route to a firm.
		 *
		 * `uq_firm_domains_domain` is the constraint the whole tenancy model
		 * rests on: a hostname resolves to one firm and no other, enforced by
		 * the database rather than by application code. It doubles as the index
		 * behind every request's domain lookup, so resolution is a single-row
		 * unique-key read.
		 *
		 * `uq_firm_domains_primary` is a functional index over
		 * `CASE WHEN is_primary = 1 THEN firm_id END`. Non-primary rows evaluate
		 * to NULL, and MySQL does not compare NULLs in a unique index, so a firm
		 * may hold many secondary domains but only ever one primary.
		 */
		queryExecute(
			"
			CREATE TABLE `firm_domains` (
				`id`         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`    BIGINT UNSIGNED NOT NULL,
				`domain`     VARCHAR(255)    NOT NULL,
				`is_primary` TINYINT(1)      NOT NULL DEFAULT 0,
				`is_active`  TINYINT(1)      NOT NULL DEFAULT 1,
				`created_at` DATETIME        NOT NULL,
				`updated_at` DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_firm_domains_domain` (`domain`),
				UNIQUE KEY `uq_firm_domains_primary` (
					( CASE WHEN `is_primary` = 1 THEN `firm_id` END )
				),
				KEY `idx_firm_domains_firm_id` (`firm_id`),
				CONSTRAINT `fk_firm_domains_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE
					ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		/**
		 * Tenant-scoped configuration.
		 *
		 * Key/value rather than a wide table: settings differ per firm and each
		 * new module brings its own, and widening a shared table for every
		 * toggle does not scale across the module set we are heading towards.
		 *
		 * `setting_key` is 191 characters so the composite unique index stays
		 * comfortably inside InnoDB's key-length limit under utf8mb4.
		 */
		queryExecute(
			"
			CREATE TABLE `firm_settings` (
				`id`            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`       BIGINT UNSIGNED NOT NULL,
				`setting_key`   VARCHAR(191)    NOT NULL,
				`setting_value` TEXT            NULL,
				`created_at`    DATETIME        NOT NULL,
				`updated_at`    DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_firm_settings_firm_key` (`firm_id`, `setting_key`),
				CONSTRAINT `fk_firm_settings_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE
					ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);
	}

	function down( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		// Children first: both carry a foreign key onto `firms`.
		queryExecute( "DROP TABLE IF EXISTS `firm_settings`", {}, options );
		queryExecute( "DROP TABLE IF EXISTS `firm_domains`", {}, options );
		queryExecute( "DROP TABLE IF EXISTS `firms`", {}, options );
	}

}
