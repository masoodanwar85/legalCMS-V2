/**
 * Permissions for matters, granted to existing firms.
 *
 * A new firm gets them from `RoleService.seedDefaultRolesForFirm()`: the owner
 * role takes the whole catalogue, and the matters module adds the staff
 * role's share when it loads (see its ModuleConfig). A firm that already
 * exists was seeded before these slugs did, so this grants them here.
 *
 * Staff open and work on matters. Setting up an ethical wall decides who may
 * see a matter, so `matters.walls` goes to the owner only.
 */
component {

	variables.PERMISSIONS = [
		{ slug : "matters.view",   name : "View matters",          description : "See matters, their clients, team, participants and timeline (except where a wall shuts the user out)." },
		{ slug : "matters.manage", name : "Manage matters",        description : "Open matters from cleared enquiries, and change their details, clients, team, participants, links and custom fields." },
		{ slug : "matters.walls",  name : "Manage ethical walls",  description : "Shut users out of a matter, or restrict a matter to named users." }
	];

	// role slug -> the slugs above it receives. The owner gets all of them.
	variables.GRANTS = {
		"owner" : [ "matters.view", "matters.manage", "matters.walls" ],
		"staff" : [ "matters.view", "matters.manage" ]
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
