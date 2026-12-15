/**
 * Permissions for intake, conflict checks and identity verification, granted to existing firms.
 *
 * A new firm gets them from `RoleService.seedDefaultRolesForFirm()`: the owner
 * role takes the whole catalogue, and the clients module adds the staff
 * role's share when it loads (see its ModuleConfig). A firm that already
 * exists was seeded before these slugs did, so this grants them here.
 *
 * Staff take enquiries, run conflict checks and record identity checks.
 * Deciding a conflict check is a lawyer's call, so `conflicts.decide` goes to
 * the owner only; a firm gives it to its solicitors' role by hand.
 */
component {

	variables.PERMISSIONS = [
		{ slug : "intake.view",      name : "View enquiries",           description : "See enquiries, their parties, consultations and conflict checks." },
		{ slug : "intake.manage",    name : "Manage enquiries",         description : "Take and edit enquiries, run conflict checks, record consents, accept, decline and convert enquiries." },
		{ slug : "conflicts.decide", name : "Decide conflict checks",   description : "Record the lawyer's decision on a conflict check." },
		{ slug : "identity.view",    name : "View identity checks",     description : "See identity verifications and who may instruct for an organisation." },
		{ slug : "identity.manage",  name : "Record identity checks",   description : "Record identity verifications and authorities to instruct." }
	];

	// role slug -> the slugs above it receives. The owner gets all of them.
	variables.GRANTS = {
		"owner" : [ "intake.view", "intake.manage", "conflicts.decide", "identity.view", "identity.manage" ],
		"staff" : [ "intake.view", "intake.manage", "identity.view", "identity.manage" ]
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
