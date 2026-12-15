/**
 * Permissions for the firm structure and staff, granted to existing firms.
 *
 * A new firm gets them from `RoleService.seedDefaultRolesForFirm()`: the owner
 * role takes the whole catalogue and the staff role lists `staff.view`. A firm
 * that already exists was seeded before these slugs did, so this grants them to
 * its roles of the same slugs here, the same way.
 */
component {

	variables.PERMISSIONS = [
		{ slug : "firm.structure.manage", name : "Manage firm structure", description : "Add and change the firm's offices, departments and job titles." },
		{ slug : "staff.view",            name : "View staff",            description : "List and view the firm's staff and their practising certificates." },
		{ slug : "staff.create",          name : "Create staff",          description : "Add people to the firm's staff list." },
		{ slug : "staff.update",          name : "Update staff",          description : "Edit staff, their offices, departments and practising certificates." }
	];

	// role slug -> the slugs above it receives. The owner gets all of them.
	variables.GRANTS = {
		"owner" : [ "firm.structure.manage", "staff.view", "staff.create", "staff.update" ],
		"staff" : [ "staff.view" ]
	};

	function up( schema, qb ){
		var options = arguments.schema.getDefaultOptions();
		var stamp   = now();

		for ( var permission in variables.PERMISSIONS ) {
			queryExecute(
				"
				INSERT INTO `permissions` ( `slug`, `name`, `description`, `created_at`, `updated_at` )
				VALUES ( :slug, :name, :description, :createdAt, :updatedAt )
				",
				{
					slug        : { value : permission.slug, cfsqltype : "cf_sql_varchar" },
					name        : { value : permission.name, cfsqltype : "cf_sql_varchar" },
					description : { value : permission.description, cfsqltype : "cf_sql_varchar" },
					createdAt   : { value : stamp, cfsqltype : "cf_sql_timestamp" },
					updatedAt   : { value : stamp, cfsqltype : "cf_sql_timestamp" }
				},
				options
			);
		}

		for ( var roleSlug in variables.GRANTS ) {
			for ( var permissionSlug in variables.GRANTS[ roleSlug ] ) {
				// INSERT IGNORE: a role that already holds it is left alone.
				queryExecute(
					"
					INSERT IGNORE INTO `role_permissions` ( `role_id`, `permission_id`, `created_at` )
					SELECT r.`id`, p.`id`, :stamp
					FROM `roles` r
					JOIN `permissions` p ON p.`slug` = :permissionSlug
					WHERE r.`slug` = :roleSlug
					",
					{
						roleSlug       : { value : roleSlug, cfsqltype : "cf_sql_varchar" },
						permissionSlug : { value : permissionSlug, cfsqltype : "cf_sql_varchar" },
						stamp          : { value : stamp, cfsqltype : "cf_sql_timestamp" }
					},
					options
				);
			}
		}
	}

	function down( schema, qb ){
		// Grants follow via ON DELETE CASCADE on `role_permissions`.
		for ( var permission in variables.PERMISSIONS ) {
			queryExecute(
				"DELETE FROM `permissions` WHERE `slug` = :slug",
				{ slug : { value : permission.slug, cfsqltype : "cf_sql_varchar" } },
				arguments.schema.getDefaultOptions()
			);
		}
	}

}
