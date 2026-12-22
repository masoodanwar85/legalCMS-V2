/**
 * Permissions for the communication record, granted to existing firms.
 *
 * A new firm gets them from `RoleService.seedDefaultRolesForFirm()`: the owner
 * role takes the whole catalogue, and the communications module adds the staff
 * role's share when it loads (see its ModuleConfig). A firm that already
 * exists was seeded before these slugs did, so this grants them here.
 */
component {

	variables.PERMISSIONS = [
		{ slug : "communications.view",     name : "View communications",     description : "See the emails, calls and file notes of the matters the user can see, and download their files." },
		{ slug : "communications.manage",   name : "Record communications",   description : "Save emails, record calls and file notes, correct what was typed, and withdraw entries the user recorded." },
		{ slug : "communications.withdraw", name : "Withdraw communications", description : "Withdraw an entry anyone recorded, and see what withdrawn entries said." }
	];

	// role slug -> the slugs above it receives. The owner gets all of them.
	variables.GRANTS = {
		"owner" : [ "communications.view", "communications.manage", "communications.withdraw" ],
		"staff" : [ "communications.view", "communications.manage" ]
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
