/**
 * Permissions for trust accounting, granted to existing firms.
 *
 * A new firm's owner role takes the whole catalogue when it is seeded; the
 * trust module adds the staff role's share when it loads (see its
 * ModuleConfig). A firm that already exists was seeded before these slugs
 * did, so this grants them here.
 *
 * Staff can see trust ledgers on the matters they can see. Receipting,
 * withdrawing, reconciling and keeping the trust accounts go to the owner,
 * who can grant them: withdrawals stay with the people the law practice
 * names as authorised to sign (Uniform General Rules r 43(2), as we read it).
 */
component {

	variables.PERMISSIONS = [
		{ slug : "trust.view",      name : "View trust ledgers",      description : "See trust ledgers, their transactions and statements on the matters the user can see." },
		{ slug : "trust.receipt",   name : "Receipt trust money",     description : "Open trust ledgers and record trust money received." },
		{ slug : "trust.withdraw",  name : "Withdraw trust money",    description : "Record authorities, pay money out of trust, transfer between ledgers and reverse a trust transaction entered in error." },
		{ slug : "trust.reconcile", name : "Reconcile trust accounts", description : "Prepare and review the monthly reconciliation of a trust account, and record trust account statements given." },
		{ slug : "trust.manage",    name : "Keep trust accounts",     description : "Record the law practice's trust accounts, and close them." }
	];

	// role slug -> the slugs above it receives. The owner gets all of them.
	variables.GRANTS = {
		"owner" : [ "trust.view", "trust.receipt", "trust.withdraw", "trust.reconcile", "trust.manage" ],
		"staff" : [ "trust.view" ]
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
