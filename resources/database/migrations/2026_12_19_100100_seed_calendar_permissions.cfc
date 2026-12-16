/**
 * Permissions for the calendar, legal deadlines and court proceedings,
 * granted to existing firms.
 *
 * A new firm gets them from `RoleService.seedDefaultRolesForFirm()`: the owner
 * role takes the whole catalogue, and the calendar module adds the staff
 * role's share when it loads (see its ModuleConfig). A firm that already
 * exists was seeded before these slugs did, so this grants them here.
 *
 * Staff see and record deadlines, events and court work. Verifying a legal
 * deadline against its source goes to the owner, who can grant it to a
 * solicitors' role.
 */
component {

	variables.PERMISSIONS = [
		{ slug : "calendar.view",      name : "View calendar and deadlines", description : "See the calendar, and the events and legal deadlines of the matters the user can see." },
		{ slug : "calendar.manage",    name : "Manage calendar and deadlines", description : "Add and change events and legal deadlines, change a deadline's date with a reason, and mark one met." },
		{ slug : "deadlines.verify",   name : "Verify deadlines",            description : "Confirm a legal deadline, or a court order's obligation, against its source (never one the user set themselves)." },
		{ slug : "proceedings.view",   name : "View court proceedings",       description : "See proceedings, parties, hearings, orders, filings and service on the matters the user can see." },
		{ slug : "proceedings.manage", name : "Manage court proceedings",     description : "Record proceedings, parties, hearings and adjournments, orders and their obligations, filings and service." }
	];

	// role slug -> the slugs above it receives. The owner gets all of them.
	variables.GRANTS = {
		"owner" : [ "calendar.view", "calendar.manage", "deadlines.verify", "proceedings.view", "proceedings.manage" ],
		"staff" : [ "calendar.view", "calendar.manage", "proceedings.view", "proceedings.manage" ]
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
