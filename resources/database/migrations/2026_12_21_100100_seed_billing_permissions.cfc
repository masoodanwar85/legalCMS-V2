/**
 * Permissions for billing, granted to existing firms.
 *
 * A new firm gets them from `RoleService.seedDefaultRolesForFirm()`: the owner
 * role takes the whole catalogue, and the billing module adds the staff role's
 * share when it loads (see its ModuleConfig). A firm that already exists was
 * seeded before these slugs did, so this grants them here.
 *
 * Staff record time and disbursements and prepare draft invoices. Issuing an
 * invoice or a credit note, recording payments and setting billing rates go
 * to the owner, who can grant them to an accounts role.
 */
component {

	variables.PERMISSIONS = [
		{ slug : "billing.view",     name : "View billing",          description : "See time, disbursements, costs records, invoices and payments on the matters the user can see." },
		{ slug : "billing.manage",   name : "Manage billing",        description : "Record time and disbursements, keep estimates, disclosures, agreements and charging rules, and prepare draft invoices." },
		{ slug : "billing.issue",    name : "Issue invoices",        description : "Issue a draft invoice, which fixes it for good, and issue credit notes against it." },
		{ slug : "billing.payments", name : "Record payments",       description : "Record payments received, allocate them to invoices, and reverse a payment entered in error." },
		{ slug : "billing.rates",    name : "Set billing rates",     description : "Set fee earners' hourly rates from a date." }
	];

	// role slug -> the slugs above it receives. The owner gets all of them.
	variables.GRANTS = {
		"owner" : [ "billing.view", "billing.manage", "billing.issue", "billing.payments", "billing.rates" ],
		"staff" : [ "billing.view", "billing.manage" ]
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
