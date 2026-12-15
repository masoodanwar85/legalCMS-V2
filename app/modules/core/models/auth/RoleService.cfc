/**
 * Role and permission administration, per firm.
 *
 * Roles belong to a tenant, so every method here takes or derives a `firmId`
 * and no lookup is ever by slug alone.
 */
component singleton accessors="true" {

	property name="roleRepository"       inject="RoleRepository@core";
	property name="slugifier"        inject="Slugifier@core";
	property name="permissionRepository" inject="PermissionRepository@core";
	property name="firmRepository"       inject="FirmRepository@core";
	property name="wirebox"              inject="wirebox";

	/**
	 * The roles a newly provisioned firm starts with.
	 *
	 * Two, deliberately. `owner` needs every Core permission or nobody can
	 * administer the new firm at all. `staff` exists so there is a
	 * non-privileged role to hand out and so the multi-role model is actually
	 * exercised; feature modules will widen it with content permissions as they
	 * arrive. Anything more would be guessing at each client's org chart.
	 */
	/**
	 * The role every firm keeps, and that always holds every permission.
	 * Without it nobody could administer the firm, so it cannot be deleted
	 * and its permission set cannot be edited by hand.
	 */
	this.OWNER_SLUG = "owner";

	variables.DEFAULT_ROLES = [
		{
			slug        : "owner",
			name        : "Owner",
			description : "Full control of this firm.",
			// Resolved from the catalogue at seed time rather than listed here.
			// "Full control" has to keep meaning that as modules register new
			// capabilities; a hard-coded list would quietly stop being complete
			// the moment a module like Matters is installed.
			grantsEverything : true,
			permissions      : []
		},
		{
			/**
			 * Everyone else in the firm: fee earners and support staff. Core
			 * gives it read access only; each feature module (matters, clients,
			 * documents, billing) widens it with its own permissions as it
			 * arrives. Configuration and access control stay with the owner.
			 */
			slug        : "staff",
			name        : "Staff",
			description : "Day-to-day work on the firm's matters. Cannot change firm configuration or access.",
			permissions : [ "firm.view", "users.view", "roles.view", "staff.view" ]
		}
	];

	array function getDefaultRoleDefinitions(){
		return variables.DEFAULT_ROLES;
	}

	/**
	 * Widen one of the default roles. A feature module calls this from its
	 * ModuleConfig `onLoad`, so Core never lists a feature module's
	 * permissions itself:
	 *
	 *     wirebox.getInstance( "RoleService@core" ).extendDefaultRole( "staff", [ "setup.view" ] );
	 *
	 * Applies to firms seeded from then on, and to existing firms when
	 * seedDefaultRolesForFirm() is re-run. The module's migration grants the
	 * same permissions to existing firms' roles.
	 *
	 * @throws Auth.UnknownDefaultRole
	 */
	function extendDefaultRole( required string slug, required array permissions ){
		for ( var i = 1; i <= variables.DEFAULT_ROLES.len(); i++ ) {
			if ( variables.DEFAULT_ROLES[ i ].slug != arguments.slug ) {
				continue;
			}

			// Copied out, extended and written back: ACF arrays are values, so
			// appending to a copy would change nothing.
			var granted = variables.DEFAULT_ROLES[ i ].permissions;

			for ( var permissionSlug in arguments.permissions ) {
				if ( !granted.findNoCase( permissionSlug ) ) {
					granted.append( permissionSlug );
				}
			}

			variables.DEFAULT_ROLES[ i ].permissions = granted;

			return this;
		}

		throw( type = "Auth.UnknownDefaultRole", message = "No default role [#arguments.slug#]." );
	}

	/**
	 * Give a firm its starting roles.
	 *
	 * Provisioning a firm is `FirmService.createFirm()` followed by this call
	 * and then a first user. It is a separate step rather than a hook inside
	 * FirmService because tenancy has no business knowing that authorisation
	 * exists — the dependency runs one way, from access control towards
	 * tenancy, and not back.
	 *
	 * Idempotent: running it again leaves existing roles alone, but does
	 * re-apply their permission sets. That is how an existing firm picks up
	 * capabilities registered by a newly installed module — re-run this and the
	 * owner role gains the new slugs.
	 *
	 * @return The firm's roles after seeding.
	 */
	array function seedDefaultRolesForFirm( required numeric firmId ){
		if ( isNull( firmRepository.findById( arguments.firmId ) ) ) {
			throw( type = "Auth.FirmNotFound", message = "No firm with id [#arguments.firmId#]." );
		}

		for ( var definition in variables.DEFAULT_ROLES ) {
			var role = roleRepository.findBySlugForFirm( definition.slug, arguments.firmId );

			if ( isNull( role ) ) {
				role = createRole(
					firmId      = arguments.firmId,
					name        = definition.name,
					slug        = definition.slug,
					description = definition.description
				);
			}

			var grantsAll = structKeyExists( definition, "grantsEverything" ) && definition.grantsEverything;

			var slugs = grantsAll
				? permissionRepository.findAll().map( ( permission ) => permission.getSlug() )
				: definition.permissions;

			grantPermissions( role.getId(), slugs );
		}

		return roleRepository.findByFirmId( arguments.firmId );
	}

	/**
	 * @throws Auth.FirmNotFound
	 * @throws Auth.InvalidRole
	 * @throws Auth.RoleSlugAlreadyTaken
	 */
	core.models.auth.Role function createRole(
		required numeric firmId,
		required string name,
		string slug        = "",
		string description = ""
	){
		if ( isNull( firmRepository.findById( arguments.firmId ) ) ) {
			throw( type = "Auth.FirmNotFound", message = "No firm with id [#arguments.firmId#]." );
		}

		var roleName = trim( arguments.name );

		if ( !len( roleName ) ) {
			throw( type = "Auth.InvalidRole", message = "A role requires a name.", extendedInfo = "name" );
		}

		var roleSlug = len( trim( arguments.slug ) ) ? slugify( arguments.slug ) : slugify( roleName );

		if ( !len( roleSlug ) ) {
			throw(
				type    = "Auth.InvalidRole",
				message = "Could not derive a usable slug from [#roleName#]. Provide one explicitly.",
				extendedInfo = "slug"
			);
		}

		if ( roleRepository.existsBySlugForFirm( roleSlug, arguments.firmId ) ) {
			throw(
				type    = "Auth.RoleSlugAlreadyTaken",
				message = "The role slug [#roleSlug#] already exists for this firm."
			);
		}

		var role = wirebox
			.getInstance( "Role@core" )
			.setFirmId( arguments.firmId )
			.setName( roleName )
			.setSlug( roleSlug )
			.setDescription( trim( arguments.description ) );

		return roleRepository.create( role );
	}

	/**
	 * @throws Auth.RoleNotFound
	 */
	core.models.auth.Role function updateRole(
		required numeric roleId,
		string name,
		string description
	){
		var role = requireRole( arguments.roleId );

		if ( !isNull( arguments.name ) ) {
			if ( !len( trim( arguments.name ) ) ) {
				throw( type = "Auth.InvalidRole", message = "A role requires a name.", extendedInfo = "name" );
			}
			role.setName( trim( arguments.name ) );
		}

		if ( !isNull( arguments.description ) ) {
			role.setDescription( trim( arguments.description ) );
		}

		return roleRepository.update( role );
	}

	/**
	 * Assignments and grants go with the role, through the foreign keys.
	 *
	 * @throws Auth.RoleNotFound
	 * @throws Auth.RoleInUse    for the owner role, which a firm cannot lose.
	 */
	function deleteRole( required numeric roleId ){
		var role = requireRole( arguments.roleId );

		if ( isProtected( role ) ) {
			throw( type = "Auth.RoleInUse", message = "The owner role cannot be deleted." );
		}

		roleRepository.delete( arguments.roleId );
		return this;
	}

	/* ---------------------------------------------------------------------
	 * Permissions on a role
	 * ------------------------------------------------------------------ */

	/**
	 * Grant one permission to a role.
	 *
	 * @throws Auth.RoleNotFound
	 * @throws Auth.PermissionNotFound when the slug is not in the catalogue.
	 */
	function grantPermission( required numeric roleId, required string permissionSlug ){
		requireRole( arguments.roleId );

		var permission = permissionRepository.findBySlug( arguments.permissionSlug );

		if ( isNull( permission ) ) {
			throw(
				type    = "Auth.PermissionNotFound",
				message = "[#arguments.permissionSlug#] is not a registered permission.",
				detail  = "Permissions are registered by migrations, not created at runtime."
			);
		}

		roleRepository.grantPermission( arguments.roleId, permission.getId() );

		return this;
	}

	/**
	 * Grant several permissions at once.
	 *
	 * Resolves every slug in one query, and refuses the whole batch if any slug
	 * is unknown — a partially applied role is harder to notice than a failed one.
	 *
	 * @throws Auth.PermissionNotFound
	 */
	function grantPermissions( required numeric roleId, required array permissionSlugs ){
		requireRole( arguments.roleId );

		var ids     = permissionRepository.findIdsBySlugs( arguments.permissionSlugs );
		var missing = arguments.permissionSlugs.filter( ( slug ) => !ids.keyExists( slug ) );

		if ( missing.len() ) {
			throw(
				type    = "Auth.PermissionNotFound",
				message = "Unregistered permissions: #missing.toList( ', ' )#.",
				detail  = "Permissions are registered by migrations, not created at runtime."
			);
		}

		for ( var slug in arguments.permissionSlugs ) {
			roleRepository.grantPermission( arguments.roleId, ids[ slug ] );
		}

		return this;
	}

	function revokePermission( required numeric roleId, required string permissionSlug ){
		requireRole( arguments.roleId );

		var permission = permissionRepository.findBySlug( arguments.permissionSlug );

		if ( !isNull( permission ) ) {
			roleRepository.revokePermission( arguments.roleId, permission.getId() );
		}

		return this;
	}

	/**
	 * Replace a role's permissions wholesale.
	 *
	 * Validates the new set before clearing the old one, so a bad slug leaves
	 * the role as it was rather than stripped.
	 */
	function syncPermissions( required numeric roleId, required array permissionSlugs ){
		var role = requireRole( arguments.roleId );

		// The owner's set is "everything", maintained by seedDefaultRolesForFirm
		// as modules arrive. A hand-edited subset would silently stop meaning that.
		if ( isProtected( role ) ) {
			throw(
				type    = "Auth.InvalidRoleChange",
				message = "The owner role always holds every permission; its set cannot be edited."
			);
		}

		var ids     = permissionRepository.findIdsBySlugs( arguments.permissionSlugs );
		var missing = arguments.permissionSlugs.filter( ( slug ) => !ids.keyExists( slug ) );

		if ( missing.len() ) {
			throw(
				type    = "Auth.PermissionNotFound",
				message = "Unregistered permissions: #missing.toList( ', ' )#."
			);
		}

		roleRepository.revokeAllPermissions( arguments.roleId );

		for ( var slug in arguments.permissionSlugs ) {
			roleRepository.grantPermission( arguments.roleId, ids[ slug ] );
		}

		return this;
	}

	array function getPermissions( required numeric roleId ){
		return roleRepository.getPermissionSlugs( arguments.roleId );
	}

	/* ---------------------------------------------------------------------
	 * Reads
	 * ------------------------------------------------------------------ */

	function getRoleById( required numeric roleId ){
		return roleRepository.findById( arguments.roleId );
	}

	function getRoleBySlugForFirm( required string slug, required numeric firmId ){
		return roleRepository.findBySlugForFirm( arguments.slug, arguments.firmId );
	}

	array function getRolesForFirm( required numeric firmId ){
		return roleRepository.findByFirmId( arguments.firmId );
	}

	/**
	 * Is this the role a firm cannot lose or narrow?
	 */
	boolean function isProtected( required core.models.auth.Role role ){
		return arguments.role.getSlug() == this.OWNER_SLUG;
	}

	/**
	 * How many users hold the role, for the role list.
	 */
	numeric function countUsersWithRole( required numeric roleId ){
		return roleRepository.countUsersWithRole( arguments.roleId );
	}

	array function getAllPermissions(){
		return permissionRepository.findAll();
	}

	string function slugify( required string value ){
		// Delegated: five copies of this each dropped accented
		// characters instead of transliterating them.
		return slugifier.slugify( arguments.value );
	}

	private function requireRole( required numeric roleId ){
		var role = roleRepository.findById( arguments.roleId );

		if ( isNull( role ) ) {
			throw( type = "Auth.RoleNotFound", message = "No role with id [#arguments.roleId#]." );
		}

		return role;
	}

}
