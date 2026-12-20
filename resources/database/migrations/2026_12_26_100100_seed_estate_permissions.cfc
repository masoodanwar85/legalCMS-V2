/**
 * Permissions for wills and estates, granted to existing firms.
 *
 * A new firm's owner role takes the whole catalogue when it is seeded; the
 * estates module adds the staff role's share when it loads. A firm that
 * already exists was seeded before these slugs did, so this grants them here.
 *
 * Staff prepare the work. Approving it goes to the owner, who can grant it.
 */
component {

	variables.PERMISSIONS = [
		{ slug : "estates.view",    name : "View wills and estates",    description : "See wills, safe custody, estates, probate and estate accounts on the matters the user can see." },
		{ slug : "estates.manage",  name : "Manage wills and estates",  description : "Prepare wills, keep the safe custody register, run probate applications and record an estate's assets, debts and money." },
		{ slug : "estates.approve", name : "Approve wills and estates", description : "Approve a will for signing, check entitlements, approve distribution plans, hand over assets in kind and reverse estate entries." }
	];

	// role slug -> the slugs above it receives.
	variables.GRANTS = {
		"owner" : [ "estates.view", "estates.manage", "estates.approve" ],
		"staff" : [ "estates.view", "estates.manage" ]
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
