/**
 * Permissions for contacts and clients, granted to existing firms.
 *
 * A new firm gets them from `RoleService.seedDefaultRolesForFirm()`: the owner
 * role takes the whole catalogue, and the clients module adds the staff
 * role's share when it loads (see its ModuleConfig). A firm that already
 * exists was seeded before these slugs did, so this grants them here.
 *
 * Staff do the day-to-day work, so they can add and edit contacts and open
 * clients. Deleting a contact stays with the owner.
 */
component {

	variables.PERMISSIONS = [
		{ slug : "contacts.view",   name : "View contacts",   description : "Search and view the firm's contacts, their details and relationships." },
		{ slug : "contacts.manage", name : "Manage contacts", description : "Add and edit contacts, their addresses, emails, phones, aliases and relationships." },
		{ slug : "contacts.delete", name : "Delete contacts", description : "Delete a contact who has never been a client." },
		{ slug : "clients.view",    name : "View clients",    description : "See which contacts are clients, with their client numbers." },
		{ slug : "clients.manage",  name : "Manage clients",  description : "Make a contact a client, and mark a client as former." }
	];

	// role slug -> the slugs above it receives. The owner gets all of them.
	variables.GRANTS = {
		"owner" : [ "contacts.view", "contacts.manage", "contacts.delete", "clients.view", "clients.manage" ],
		"staff" : [ "contacts.view", "contacts.manage", "clients.view", "clients.manage" ]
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
