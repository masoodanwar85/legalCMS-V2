/**
 * Matters (plan module B04): the firm's units of legal work.
 *
 *   matter_stages         a firm's stages, optionally for one matter type (workflow position)
 *   matter_groups         reporting groups ("the Smith estate"), nothing more
 *   matters               the matter: number, title, type, status, stage, parent, group
 *   matter_clients        the clients a matter is for (one or more)
 *   matter_participants   other contacts in it: other side, their solicitor, expert...
 *   matter_team_members   the firm's staff working on it, and in what role
 *   matter_relationships  "related to" links between matters, either way
 *   matter_custom_fields  extra fields a firm defines, for all matters or one type
 *   matter_custom_values  their values on a matter
 *   matter_events         the matter's timeline (insert-only)
 *   matter_access         ethical walls: who is shut out of a matter, or let into a restricted one
 *
 * **Status is not stage.** Status says whether work can happen (open, on hold,
 * closed); stage says where the work is (instructions, discovery, settlement)
 * and is the firm's own list.
 *
 * **A parent matter is its own work** (an estate administration with probate
 * and a property sale under it). A group is only for reporting. A parent link
 * cannot loop; the service checks that, as MySQL cannot.
 *
 * **Walls are by user.** A `deny` row shuts a user out of a matter, whatever
 * their role. A restricted matter is visible only to users with an `allow`
 * row. Every read of a matter goes through that rule.
 *
 * Optional links to rows that can be deleted (a stage, a type, a group, a
 * parent matter, a staff member, an enquiry) are single-column SET NULL keys,
 * with the firm checked in the service. Rows that belong to a matter use
 * composite CASCADE keys, so a row can never point into another firm.
 *
 * Requires MySQL 8.0.16+ (enforced CHECK).
 */
component {

	function up( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		for ( var sql in [
			"
			CREATE TABLE `matter_stages` (
				`id`             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`        BIGINT UNSIGNED NOT NULL,
				`matter_type_id` BIGINT UNSIGNED NULL,
				`name`           VARCHAR(100)    NOT NULL,
				`sort_order`     INT             NOT NULL DEFAULT 0,
				`is_active`      TINYINT(1)      NOT NULL DEFAULT 1,
				`version`        INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`     DATETIME        NOT NULL,
				`updated_at`     DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_matter_stages_id_firm` (`id`, `firm_id`),
				KEY `ix_matter_stages_firm_type` (`firm_id`, `matter_type_id`, `sort_order`),
				KEY `ix_matter_stages_type` (`matter_type_id`, `firm_id`),
				CONSTRAINT `fk_matter_stages_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_matter_stages_type`
					FOREIGN KEY (`matter_type_id`, `firm_id`) REFERENCES `matter_types` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `matter_groups` (
				`id`          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`     BIGINT UNSIGNED NOT NULL,
				`name`        VARCHAR(150)    NOT NULL,
				`description` VARCHAR(500)    NULL,
				`version`     INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`  DATETIME        NOT NULL,
				`updated_at`  DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_matter_groups_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_matter_groups_firm_name` (`firm_id`, `name`),
				CONSTRAINT `fk_matter_groups_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `matters` (
				`id`                   BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`              BIGINT UNSIGNED NOT NULL,
				`matter_number`        VARCHAR(30)     NOT NULL,
				`title`                VARCHAR(255)    NOT NULL,
				`description`          TEXT            NULL,
				`practice_area_id`     BIGINT UNSIGNED NULL,
				`matter_type_id`       BIGINT UNSIGNED NULL,
				`matter_subtype_id`    BIGINT UNSIGNED NULL,
				`jurisdiction_id`      BIGINT UNSIGNED NULL,
				`status`               VARCHAR(20)     NOT NULL DEFAULT 'open',
				`stage_id`             BIGINT UNSIGNED NULL,
				`parent_matter_id`     BIGINT UNSIGNED NULL,
				`matter_group_id`      BIGINT UNSIGNED NULL,
				`enquiry_id`           BIGINT UNSIGNED NULL,
				`responsible_staff_id` BIGINT UNSIGNED NULL,
				`opened_on`            DATE            NOT NULL,
				`closed_on`            DATE            NULL,
				`restricted`           TINYINT(1)      NOT NULL DEFAULT 0,
				`version`              INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`           DATETIME        NOT NULL,
				`updated_at`           DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_matters_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_matters_firm_number` (`firm_id`, `matter_number`),
				KEY `ix_matters_firm_status` (`firm_id`, `status`, `opened_on`),
				KEY `ix_matters_parent` (`parent_matter_id`),
				CONSTRAINT `ck_matters_status` CHECK (`status` IN ('open', 'on_hold', 'closed')),
				CONSTRAINT `fk_matters_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_matters_area` FOREIGN KEY (`practice_area_id`) REFERENCES `practice_areas` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_matters_type` FOREIGN KEY (`matter_type_id`) REFERENCES `matter_types` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_matters_subtype` FOREIGN KEY (`matter_subtype_id`) REFERENCES `matter_subtypes` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_matters_jurisdiction` FOREIGN KEY (`jurisdiction_id`) REFERENCES `jurisdictions` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_matters_stage` FOREIGN KEY (`stage_id`) REFERENCES `matter_stages` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_matters_parent` FOREIGN KEY (`parent_matter_id`) REFERENCES `matters` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_matters_group` FOREIGN KEY (`matter_group_id`) REFERENCES `matter_groups` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_matters_enquiry` FOREIGN KEY (`enquiry_id`) REFERENCES `enquiries` (`id`) ON DELETE SET NULL,
				CONSTRAINT `fk_matters_responsible` FOREIGN KEY (`responsible_staff_id`) REFERENCES `staff` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `matter_clients` (
				`id`         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`    BIGINT UNSIGNED NOT NULL,
				`matter_id`  BIGINT UNSIGNED NOT NULL,
				`client_id`  BIGINT UNSIGNED NOT NULL,
				`is_primary` TINYINT(1)      NOT NULL DEFAULT 0,
				`created_at` DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_matter_clients_matter_client` (`matter_id`, `client_id`),
				KEY `ix_matter_clients_matter` (`matter_id`, `firm_id`),
				KEY `ix_matter_clients_client` (`client_id`, `firm_id`),
				CONSTRAINT `fk_matter_clients_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_matter_clients_client`
					FOREIGN KEY (`client_id`, `firm_id`) REFERENCES `clients` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `matter_participants` (
				`id`          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`     BIGINT UNSIGNED NOT NULL,
				`matter_id`   BIGINT UNSIGNED NOT NULL,
				`contact_id`  BIGINT UNSIGNED NOT NULL,
				`role`        VARCHAR(30)     NOT NULL,
				`description` VARCHAR(255)    NULL,
				`reference`   VARCHAR(100)    NULL,
				`created_at`  DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_matter_participants_matter_contact_role` (`matter_id`, `contact_id`, `role`),
				KEY `ix_matter_participants_matter` (`matter_id`, `firm_id`),
				KEY `ix_matter_participants_contact` (`contact_id`, `firm_id`),
				CONSTRAINT `ck_matter_participants_role` CHECK (`role` IN (
					'other_party', 'other_party_solicitor', 'barrister', 'expert', 'witness',
					'beneficiary', 'executor', 'agent', 'referrer', 'other'
				)),
				CONSTRAINT `fk_matter_participants_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_matter_participants_contact`
					FOREIGN KEY (`contact_id`, `firm_id`) REFERENCES `contacts` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `matter_team_members` (
				`id`         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`    BIGINT UNSIGNED NOT NULL,
				`matter_id`  BIGINT UNSIGNED NOT NULL,
				`staff_id`   BIGINT UNSIGNED NOT NULL,
				`role`       VARCHAR(30)     NOT NULL,
				`created_at` DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_matter_team_members_matter_staff` (`matter_id`, `staff_id`),
				KEY `ix_matter_team_members_matter` (`matter_id`, `firm_id`),
				KEY `ix_matter_team_members_staff` (`staff_id`, `firm_id`),
				CONSTRAINT `ck_matter_team_members_role` CHECK (`role` IN (
					'responsible', 'supervisor', 'lawyer', 'paralegal', 'assistant', 'other'
				)),
				CONSTRAINT `fk_matter_team_members_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_matter_team_members_staff`
					FOREIGN KEY (`staff_id`, `firm_id`) REFERENCES `staff` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `matter_relationships` (
				`id`                BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`           BIGINT UNSIGNED NOT NULL,
				`matter_id`         BIGINT UNSIGNED NOT NULL,
				`related_matter_id` BIGINT UNSIGNED NOT NULL,
				`note`              VARCHAR(255)    NULL,
				`created_at`        DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_matter_relationships_pair` (`matter_id`, `related_matter_id`),
				KEY `ix_matter_relationships_matter` (`matter_id`, `firm_id`),
				KEY `ix_matter_relationships_related` (`related_matter_id`, `firm_id`),
				CONSTRAINT `fk_matter_relationships_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_matter_relationships_related`
					FOREIGN KEY (`related_matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `matter_custom_fields` (
				`id`             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`        BIGINT UNSIGNED NOT NULL,
				`matter_type_id` BIGINT UNSIGNED NULL,
				`field_key`      VARCHAR(50)     NOT NULL,
				`label`          VARCHAR(150)    NOT NULL,
				`field_type`     VARCHAR(20)     NOT NULL,
				`choices`        JSON            NULL,
				`is_required`    TINYINT(1)      NOT NULL DEFAULT 0,
				`sort_order`     INT             NOT NULL DEFAULT 0,
				`is_active`      TINYINT(1)      NOT NULL DEFAULT 1,
				`version`        INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`     DATETIME        NOT NULL,
				`updated_at`     DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_matter_custom_fields_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_matter_custom_fields_firm_key` (`firm_id`, `field_key`),
				KEY `ix_matter_custom_fields_type` (`matter_type_id`, `firm_id`),
				CONSTRAINT `ck_matter_custom_fields_type` CHECK (`field_type` IN ('text', 'number', 'date', 'yes_no', 'choice')),
				CONSTRAINT `fk_matter_custom_fields_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_matter_custom_fields_matter_type`
					FOREIGN KEY (`matter_type_id`, `firm_id`) REFERENCES `matter_types` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `matter_custom_values` (
				`id`         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`    BIGINT UNSIGNED NOT NULL,
				`matter_id`  BIGINT UNSIGNED NOT NULL,
				`field_id`   BIGINT UNSIGNED NOT NULL,
				`value`      TEXT            NOT NULL,
				`updated_at` DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_matter_custom_values_matter_field` (`matter_id`, `field_id`),
				KEY `ix_matter_custom_values_matter` (`matter_id`, `firm_id`),
				KEY `ix_matter_custom_values_field` (`field_id`, `firm_id`),
				CONSTRAINT `fk_matter_custom_values_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_matter_custom_values_field`
					FOREIGN KEY (`field_id`, `firm_id`) REFERENCES `matter_custom_fields` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `matter_events` (
				`id`          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`     BIGINT UNSIGNED NOT NULL,
				`matter_id`   BIGINT UNSIGNED NOT NULL,
				`occurred_at` DATETIME        NOT NULL,
				`kind`        VARCHAR(40)     NOT NULL,
				`summary`     VARCHAR(500)    NOT NULL,
				`body`        TEXT            NULL,
				`user_id`     BIGINT UNSIGNED NULL,
				`user_name`   VARCHAR(150)    NOT NULL,
				PRIMARY KEY (`id`),
				KEY `ix_matter_events_matter` (`matter_id`, `firm_id`, `occurred_at`),
				CONSTRAINT `fk_matter_events_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_matter_events_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `matter_access` (
				`id`              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`         BIGINT UNSIGNED NOT NULL,
				`matter_id`       BIGINT UNSIGNED NOT NULL,
				`user_id`         BIGINT UNSIGNED NOT NULL,
				`access`          VARCHAR(10)     NOT NULL,
				`reason`          VARCHAR(500)    NULL,
				`recorded_by_name` VARCHAR(150)   NOT NULL,
				`created_at`      DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_matter_access_matter_user` (`matter_id`, `user_id`),
				KEY `ix_matter_access_matter` (`matter_id`, `firm_id`),
				KEY `ix_matter_access_user` (`user_id`, `firm_id`),
				CONSTRAINT `ck_matter_access_access` CHECK (`access` IN ('allow', 'deny')),
				CONSTRAINT `fk_matter_access_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_matter_access_user`
					FOREIGN KEY (`user_id`, `firm_id`) REFERENCES `users` (`id`, `firm_id`) ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			"
		] ) {
			queryExecute( sql, {}, options );
		}
	}

	function down( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		for ( var table in [
			"matter_access",
			"matter_events",
			"matter_custom_values",
			"matter_custom_fields",
			"matter_relationships",
			"matter_team_members",
			"matter_participants",
			"matter_clients",
			"matters",
			"matter_groups",
			"matter_stages"
		] ) {
			queryExecute( "DROP TABLE IF EXISTS `#table#`", {}, options );
		}
	}

}
