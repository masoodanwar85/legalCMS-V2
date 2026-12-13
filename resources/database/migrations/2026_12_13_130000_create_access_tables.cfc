/**
 * Group 3: identity and access: users, roles, permissions.
 *
 * Shape follows the two decisions taken for this group:
 *
 *   1. A user belongs to exactly one firm. The single exception is the platform
 *      super admin, who belongs to none and reaches all of them.
 *   2. Roles are defined per firm, so each client can shape its own. Permissions
 *      are a global catalogue, because they describe what the *code* can do and
 *      are registered by Core and by feature modules, not by clients.
 *
 * Raw DDL for the same reason as the tenancy migration: engine, charset, composite foreign
 * keys and functional indexes are the point here, and qb's schema builder emits
 * none of them.
 *
 * Requires MySQL 8.0.13+ (functional index) and 8.0.16+ (enforced CHECK).
 */
component {

	function up( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		/**
		 * A person who can sign in.
		 *
		 * Tenancy is encoded structurally: `firm_id IS NULL` *is* the platform
		 * super admin, and any other row belongs to exactly one firm. There is
		 * deliberately no separate `is_super_admin` flag, because a flag and a
		 * `firm_id` can contradict each other — and the contradictory row is
		 * precisely the one that would slip past every firm-scoped check. With
		 * one column carrying the fact, the bad state cannot be represented.
		 *
		 * A CHECK constraint reconciling a flag against `firm_id` was the first
		 * design, but MySQL refuses a CHECK on a column that also carries a
		 * foreign key referential action, and keeping `ON DELETE CASCADE`
		 * consistent with the tenancy tables matters more than the flag did.
		 *
		 * `uq_users_scope_email` makes email unique *within* a tenant rather
		 * than globally, because two unrelated clients may legitimately have a
		 * user at the same address. `COALESCE(firm_id, 0)` is a functional key
		 * part so that super admins — whose `firm_id` is NULL — still collide
		 * with each other; a plain `(firm_id, email)` index would not, since
		 * MySQL never treats two NULLs as equal.
		 *
		 * `uq_users_id_firm` exists only to be the target of a composite
		 * foreign key from `user_roles`. See that table for why.
		 */
		queryExecute(
			"
			CREATE TABLE `users` (
				`id`            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`       BIGINT UNSIGNED NULL,
				`name`          VARCHAR(150)    NOT NULL,
				`email`         VARCHAR(191)    NOT NULL,
				`password_hash` VARCHAR(255)    NOT NULL,
				`status`        VARCHAR(20)     NOT NULL DEFAULT 'active',
				`created_at`    DATETIME        NOT NULL,
				`updated_at`    DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_users_scope_email` ( ( COALESCE(`firm_id`, 0) ), `email` ),
				UNIQUE KEY `uq_users_id_firm` (`id`, `firm_id`),
				KEY `idx_users_firm_id` (`firm_id`),
				KEY `idx_users_status` (`status`),
				CONSTRAINT `ck_users_status` CHECK (`status` IN ('active','inactive')),
				CONSTRAINT `fk_users_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE
					ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		/**
		 * A named bundle of permissions, owned by one firm.
		 *
		 * `uq_roles_id_firm` is, again, a composite foreign key target.
		 */
		queryExecute(
			"
			CREATE TABLE `roles` (
				`id`          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`     BIGINT UNSIGNED NOT NULL,
				`name`        VARCHAR(100)    NOT NULL,
				`slug`        VARCHAR(100)    NOT NULL,
				`description` VARCHAR(255)    NULL,
				`created_at`  DATETIME        NOT NULL,
				`updated_at`  DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_roles_firm_slug` (`firm_id`, `slug`),
				UNIQUE KEY `uq_roles_id_firm` (`id`, `firm_id`),
				CONSTRAINT `fk_roles_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`)
					ON DELETE CASCADE
					ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		/**
		 * The catalogue of things the software can do.
		 *
		 * Global, and deliberately not firm-scoped: a permission such as
		 * `matters.close` is defined by the Matters module's code, not by a
		 * client. Clients compose these into their own roles instead.
		 */
		queryExecute(
			"
			CREATE TABLE `permissions` (
				`id`          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`slug`        VARCHAR(100)    NOT NULL,
				`name`        VARCHAR(150)    NOT NULL,
				`description` VARCHAR(255)    NULL,
				`created_at`  DATETIME        NOT NULL,
				`updated_at`  DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_permissions_slug` (`slug`)
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		/**
		 * Which permissions a role grants.
		 *
		 * The composite primary key is the uniqueness rule: a role cannot be
		 * granted the same permission twice, so granting is idempotent.
		 */
		queryExecute(
			"
			CREATE TABLE `role_permissions` (
				`role_id`       BIGINT UNSIGNED NOT NULL,
				`permission_id` BIGINT UNSIGNED NOT NULL,
				`created_at`    DATETIME        NOT NULL,
				PRIMARY KEY (`role_id`, `permission_id`),
				KEY `idx_role_permissions_permission_id` (`permission_id`),
				CONSTRAINT `fk_role_permissions_role`
					FOREIGN KEY (`role_id`) REFERENCES `roles` (`id`)
					ON DELETE CASCADE
					ON UPDATE CASCADE,
				CONSTRAINT `fk_role_permissions_permission`
					FOREIGN KEY (`permission_id`) REFERENCES `permissions` (`id`)
					ON DELETE CASCADE
					ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			{},
			options
		);

		/**
		 * Which roles a user holds.
		 *
		 * `firm_id` is carried here even though it is derivable, so that both
		 * foreign keys can be composite: the user must belong to that firm AND
		 * the role must belong to that firm. Assigning firm A's role to firm B's
		 * user therefore fails in the database, not merely in a service method
		 * someone might forget to call. In a shared-database tenancy model,
		 * cross-tenant privilege assignment is the single worst bug available,
		 * so it is worth one denormalised column to make it unrepresentable.
		 */
		queryExecute(
			"
			CREATE TABLE `user_roles` (
				`user_id`    BIGINT UNSIGNED NOT NULL,
				`role_id`    BIGINT UNSIGNED NOT NULL,
				`firm_id`    BIGINT UNSIGNED NOT NULL,
				`created_at` DATETIME        NOT NULL,
				PRIMARY KEY (`user_id`, `role_id`),
				KEY `idx_user_roles_role_id` (`role_id`),
				KEY `idx_user_roles_firm_id` (`firm_id`),
				CONSTRAINT `fk_user_roles_user`
					FOREIGN KEY (`user_id`, `firm_id`) REFERENCES `users` (`id`, `firm_id`)
					ON DELETE CASCADE
					ON UPDATE CASCADE,
				CONSTRAINT `fk_user_roles_role`
					FOREIGN KEY (`role_id`, `firm_id`) REFERENCES `roles` (`id`, `firm_id`)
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

		// Join tables first, then the tables they reference.
		queryExecute( "DROP TABLE IF EXISTS `user_roles`", {}, options );
		queryExecute( "DROP TABLE IF EXISTS `role_permissions`", {}, options );
		queryExecute( "DROP TABLE IF EXISTS `permissions`", {}, options );
		queryExecute( "DROP TABLE IF EXISTS `roles`", {}, options );
		queryExecute( "DROP TABLE IF EXISTS `users`", {}, options );
	}

}
