/**
 * Workflow and tasks (plan modules B05 and B06).
 *
 *   workflow_templates     a firm's named workflow, optionally for one matter type
 *   workflow_versions      its numbered versions: draft, published, retired
 *   workflow_stages        stages of a version; steps in one stage may run side by side
 *   workflow_steps         the tasks a version will create: offsets, role, approval, condition, checklist
 *   workflow_dependencies  a step that must wait for another step of the same version
 *   workflow_instances     a version started on a matter
 *   tasks                  the work itself, from a workflow or added by hand
 *   task_assignments       who does it, who approves it, who it was escalated to
 *   task_dependencies      a task that must wait for another task of the same matter
 *   task_checklists        the items to tick off before a task can be completed
 *
 * **An instance is pinned to its version.** Starting a workflow copies its
 * steps into tasks, so publishing a new version later changes nothing that
 * has already started. A published version can no longer be edited.
 *
 * **Task dates are the firm's own working dates**, not legal deadlines. A
 * court or statutory deadline, with its source and revisions, belongs to the
 * calendar (B07); moving a task never moves one.
 *
 * Child rows use composite `(x_id, firm_id)` CASCADE keys, so a row can never
 * point into another firm. The optional matter type of a template is a
 * single-column SET NULL key, with the firm checked in the service.
 *
 * Requires MySQL 8.0.16+ (enforced CHECK).
 */
component {

	function up( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		for ( var sql in [
			"
			CREATE TABLE `workflow_templates` (
				`id`                 BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`            BIGINT UNSIGNED NOT NULL,
				`name`               VARCHAR(150)    NOT NULL,
				`description`        VARCHAR(1000)   NULL,
				`matter_type_id`     BIGINT UNSIGNED NULL,
				`is_active`          TINYINT(1)      NOT NULL DEFAULT 1,
				`version`            INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`         DATETIME        NOT NULL,
				`updated_at`         DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_workflow_templates_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_workflow_templates_firm_name` (`firm_id`, `name`),
				KEY `ix_workflow_templates_type` (`matter_type_id`),
				CONSTRAINT `fk_workflow_templates_firm`
					FOREIGN KEY (`firm_id`) REFERENCES `firms` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_workflow_templates_type`
					FOREIGN KEY (`matter_type_id`) REFERENCES `matter_types` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `workflow_versions` (
				`id`             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`        BIGINT UNSIGNED NOT NULL,
				`template_id`    BIGINT UNSIGNED NOT NULL,
				`version_number` INT UNSIGNED    NOT NULL,
				`status`         VARCHAR(20)     NOT NULL DEFAULT 'draft',
				`notes`          VARCHAR(1000)   NULL,
				`published_at`   DATETIME        NULL,
				`published_by`   VARCHAR(150)    NULL,
				`version`        INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`     DATETIME        NOT NULL,
				`updated_at`     DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_workflow_versions_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_workflow_versions_number` (`template_id`, `version_number`),
				KEY `ix_workflow_versions_template` (`template_id`, `firm_id`),
				CONSTRAINT `ck_workflow_versions_status` CHECK (`status` IN ('draft', 'published', 'retired')),
				CONSTRAINT `fk_workflow_versions_template`
					FOREIGN KEY (`template_id`, `firm_id`) REFERENCES `workflow_templates` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `workflow_stages` (
				`id`                  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`             BIGINT UNSIGNED NOT NULL,
				`workflow_version_id` BIGINT UNSIGNED NOT NULL,
				`name`                VARCHAR(150)    NOT NULL,
				`sort_order`          INT             NOT NULL DEFAULT 0,
				`version`             INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`          DATETIME        NOT NULL,
				`updated_at`          DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_workflow_stages_id_firm` (`id`, `firm_id`),
				KEY `ix_workflow_stages_version` (`workflow_version_id`, `firm_id`, `sort_order`),
				CONSTRAINT `fk_workflow_stages_version`
					FOREIGN KEY (`workflow_version_id`, `firm_id`) REFERENCES `workflow_versions` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `workflow_steps` (
				`id`                  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`             BIGINT UNSIGNED NOT NULL,
				`workflow_version_id` BIGINT UNSIGNED NOT NULL,
				`stage_id`            BIGINT UNSIGNED NULL,
				`title`               VARCHAR(255)    NOT NULL,
				`description`         TEXT            NULL,
				`due_offset_days`     INT             NULL,
				`remind_before_days`  INT UNSIGNED    NULL,
				`escalate_after_days` INT UNSIGNED    NULL,
				`assign_role`         VARCHAR(20)     NULL,
				`needs_approval`      TINYINT(1)      NOT NULL DEFAULT 0,
				`condition_field_key` VARCHAR(50)     NULL,
				`condition_value`     VARCHAR(255)    NULL,
				`checklist`           JSON            NULL,
				`sort_order`          INT             NOT NULL DEFAULT 0,
				`version`             INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`          DATETIME        NOT NULL,
				`updated_at`          DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_workflow_steps_id_firm` (`id`, `firm_id`),
				KEY `ix_workflow_steps_version` (`workflow_version_id`, `firm_id`, `sort_order`),
				KEY `ix_workflow_steps_stage` (`stage_id`, `firm_id`),
				CONSTRAINT `ck_workflow_steps_role` CHECK (`assign_role` IS NULL OR `assign_role` IN
					('responsible', 'supervisor', 'lawyer', 'paralegal', 'assistant', 'other')),
				CONSTRAINT `fk_workflow_steps_version`
					FOREIGN KEY (`workflow_version_id`, `firm_id`) REFERENCES `workflow_versions` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_workflow_steps_stage`
					FOREIGN KEY (`stage_id`) REFERENCES `workflow_stages` (`id`) ON DELETE SET NULL
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `workflow_dependencies` (
				`id`                 BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`            BIGINT UNSIGNED NOT NULL,
				`step_id`            BIGINT UNSIGNED NOT NULL,
				`depends_on_step_id` BIGINT UNSIGNED NOT NULL,
				`created_at`         DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_workflow_dependencies_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_workflow_dependencies_pair` (`step_id`, `depends_on_step_id`),
				KEY `ix_workflow_dependencies_on` (`depends_on_step_id`, `firm_id`),
				CONSTRAINT `fk_workflow_dependencies_step`
					FOREIGN KEY (`step_id`, `firm_id`) REFERENCES `workflow_steps` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_workflow_dependencies_on`
					FOREIGN KEY (`depends_on_step_id`, `firm_id`) REFERENCES `workflow_steps` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `workflow_instances` (
				`id`                  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`             BIGINT UNSIGNED NOT NULL,
				`matter_id`           BIGINT UNSIGNED NOT NULL,
				`workflow_version_id` BIGINT UNSIGNED NOT NULL,
				`status`              VARCHAR(20)     NOT NULL DEFAULT 'active',
				`started_on`          DATE            NOT NULL,
				`started_by`          VARCHAR(150)    NOT NULL,
				`finished_at`         DATETIME        NULL,
				`version`             INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`          DATETIME        NOT NULL,
				`updated_at`          DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_workflow_instances_id_firm` (`id`, `firm_id`),
				KEY `ix_workflow_instances_matter` (`matter_id`, `firm_id`),
				KEY `ix_workflow_instances_version` (`workflow_version_id`, `firm_id`),
				CONSTRAINT `ck_workflow_instances_status` CHECK (`status` IN ('active', 'completed', 'cancelled')),
				CONSTRAINT `fk_workflow_instances_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_workflow_instances_version`
					FOREIGN KEY (`workflow_version_id`, `firm_id`) REFERENCES `workflow_versions` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `tasks` (
				`id`                   BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`              BIGINT UNSIGNED NOT NULL,
				`matter_id`            BIGINT UNSIGNED NOT NULL,
				`workflow_instance_id` BIGINT UNSIGNED NULL,
				`workflow_step_id`     BIGINT UNSIGNED NULL,
				`stage_name`           VARCHAR(150)    NULL,
				`title`                VARCHAR(255)    NOT NULL,
				`description`          TEXT            NULL,
				`status`               VARCHAR(20)     NOT NULL DEFAULT 'open',
				`priority`             VARCHAR(10)     NOT NULL DEFAULT 'normal',
				`due_on`               DATE            NULL,
				`remind_on`            DATE            NULL,
				`escalate_on`          DATE            NULL,
				`escalated_at`         DATETIME        NULL,
				`needs_approval`       TINYINT(1)      NOT NULL DEFAULT 0,
				`submitted_by_user_id` BIGINT UNSIGNED NULL,
				`completed_at`         DATETIME        NULL,
				`completed_by`         VARCHAR(150)    NULL,
				`approved_by`          VARCHAR(150)    NULL,
				`approval_note`        VARCHAR(1000)   NULL,
				`sort_order`           INT             NOT NULL DEFAULT 0,
				`version`              INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at`           DATETIME        NOT NULL,
				`updated_at`           DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_tasks_id_firm` (`id`, `firm_id`),
				KEY `ix_tasks_matter` (`matter_id`, `firm_id`, `status`),
				KEY `ix_tasks_instance` (`workflow_instance_id`, `firm_id`),
				KEY `ix_tasks_firm_due` (`firm_id`, `status`, `due_on`),
				KEY `ix_tasks_firm_escalate` (`firm_id`, `status`, `escalate_on`),
				CONSTRAINT `ck_tasks_status` CHECK (`status` IN ('open', 'awaiting_approval', 'done', 'cancelled')),
				CONSTRAINT `ck_tasks_priority` CHECK (`priority` IN ('low', 'normal', 'high')),
				CONSTRAINT `fk_tasks_matter`
					FOREIGN KEY (`matter_id`, `firm_id`) REFERENCES `matters` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_tasks_instance`
					FOREIGN KEY (`workflow_instance_id`, `firm_id`) REFERENCES `workflow_instances` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `task_assignments` (
				`id`         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`    BIGINT UNSIGNED NOT NULL,
				`task_id`    BIGINT UNSIGNED NOT NULL,
				`staff_id`   BIGINT UNSIGNED NOT NULL,
				`role`       VARCHAR(20)     NOT NULL DEFAULT 'assignee',
				`created_at` DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_task_assignments_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_task_assignments_task_staff_role` (`task_id`, `staff_id`, `role`),
				KEY `ix_task_assignments_staff` (`staff_id`, `firm_id`),
				CONSTRAINT `ck_task_assignments_role` CHECK (`role` IN ('assignee', 'approver', 'escalation')),
				CONSTRAINT `fk_task_assignments_task`
					FOREIGN KEY (`task_id`, `firm_id`) REFERENCES `tasks` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_task_assignments_staff`
					FOREIGN KEY (`staff_id`, `firm_id`) REFERENCES `staff` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `task_dependencies` (
				`id`                 BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`            BIGINT UNSIGNED NOT NULL,
				`task_id`            BIGINT UNSIGNED NOT NULL,
				`depends_on_task_id` BIGINT UNSIGNED NOT NULL,
				`created_at`         DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_task_dependencies_id_firm` (`id`, `firm_id`),
				UNIQUE KEY `uq_task_dependencies_pair` (`task_id`, `depends_on_task_id`),
				KEY `ix_task_dependencies_on` (`depends_on_task_id`, `firm_id`),
				CONSTRAINT `fk_task_dependencies_task`
					FOREIGN KEY (`task_id`, `firm_id`) REFERENCES `tasks` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE,
				CONSTRAINT `fk_task_dependencies_on`
					FOREIGN KEY (`depends_on_task_id`, `firm_id`) REFERENCES `tasks` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			",
			"
			CREATE TABLE `task_checklists` (
				`id`         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
				`firm_id`    BIGINT UNSIGNED NOT NULL,
				`task_id`    BIGINT UNSIGNED NOT NULL,
				`label`      VARCHAR(255)    NOT NULL,
				`is_done`    TINYINT(1)      NOT NULL DEFAULT 0,
				`done_at`    DATETIME        NULL,
				`done_by`    VARCHAR(150)    NULL,
				`sort_order` INT             NOT NULL DEFAULT 0,
				`version`    INT UNSIGNED    NOT NULL DEFAULT 1,
				`created_at` DATETIME        NOT NULL,
				`updated_at` DATETIME        NOT NULL,
				PRIMARY KEY (`id`),
				UNIQUE KEY `uq_task_checklists_id_firm` (`id`, `firm_id`),
				KEY `ix_task_checklists_task` (`task_id`, `firm_id`, `sort_order`),
				CONSTRAINT `fk_task_checklists_task`
					FOREIGN KEY (`task_id`, `firm_id`) REFERENCES `tasks` (`id`, `firm_id`)
					ON DELETE CASCADE ON UPDATE CASCADE
			) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
			"
		] ) {
			queryExecute( sql, {}, options );
		}
	}

	function down( schema, qb ){
		var options = arguments.schema.getDefaultOptions();

		for ( var table in [
			"task_checklists",
			"task_dependencies",
			"task_assignments",
			"tasks",
			"workflow_instances",
			"workflow_dependencies",
			"workflow_steps",
			"workflow_stages",
			"workflow_versions",
			"workflow_templates"
		] ) {
			queryExecute( "DROP TABLE IF EXISTS `#table#`", {}, options );
		}
	}

}
