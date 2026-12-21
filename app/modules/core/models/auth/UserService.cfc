/**
 * User administration.
 *
 * Validates, normalises and orchestrates; renders nothing and knows no HTTP, so
 * the same calls back an admin screen, a REST endpoint and a future GraphQL
 * mutation.
 *
 * Every method that takes a `firmId` means it: a user is created within a firm,
 * found within a firm, listed within a firm. The only unscoped path is the
 * deliberate super-admin one, which is named as such.
 */
component singleton accessors="true" {

	property name="userRepository"  inject="UserRepository@core";
	property name="roleRepository"  inject="RoleRepository@core";
	property name="firmRepository"  inject="FirmRepository@core";
	property name="passwordService" inject="PasswordService@core";
	property name="wirebox"         inject="wirebox";

	// The role a firm must always have one active holder of. Same value as
	// RoleService.OWNER_SLUG; repeated rather than injected so the two
	// services do not depend on each other.
	variables.OWNER_SLUG = "owner";

	/**
	 * Create a user belonging to one firm.
	 *
	 * @firmId   The owning firm.
	 * @name     Display name.
	 * @email    Login identifier, unique within the firm.
	 * @password Plain text; hashed here and never stored or logged as given.
	 * @status   `active` or `inactive`.
	 *
	 * @throws Auth.FirmNotFound
	 * @throws Auth.InvalidUser
	 * @throws Auth.EmailAlreadyTaken
	 * @throws Auth.WeakPassword
	 */
	core.models.auth.User function createUser(
		required numeric firmId,
		required string name,
		required string email,
		required string password,
		string status = "active"
	){
		if ( isNull( firmRepository.findById( arguments.firmId ) ) ) {
			throw( type = "Auth.FirmNotFound", message = "No firm with id [#arguments.firmId#]." );
		}

		var emailAddress = normalizeEmail( arguments.email );
		validateUserInput( arguments.name, emailAddress, arguments.status );

		if ( userRepository.existsByEmailInScope( emailAddress, arguments.firmId ) ) {
			throw(
				type    = "Auth.EmailAlreadyTaken",
				message = "The email [#emailAddress#] is already registered for this firm.",
				extendedInfo = "email"
			);
		}

		var user = wirebox
			.getInstance( "User@core" )
			.setFirmId( arguments.firmId )
			.setName( trim( arguments.name ) )
			.setEmail( emailAddress )
			.setPasswordHash( passwordService.hashPassword( arguments.password ) )
			.setStatus( arguments.status );

		return userRepository.create( user );
	}

	/**
	 * Create a platform super admin, who belongs to no firm and reaches all of
	 * them.
	 *
	 * Separate from `createUser` on purpose. Granting cross-tenant reach should
	 * be an explicit call that reads as what it is, not a nullable argument
	 * someone can pass by accident.
	 *
	 * @throws Auth.EmailAlreadyTaken when another super admin uses that address.
	 */
	core.models.auth.User function createSuperAdmin(
		required string name,
		required string email,
		required string password,
		string status = "active"
	){
		var emailAddress = normalizeEmail( arguments.email );
		validateUserInput( arguments.name, emailAddress, arguments.status );

		if ( userRepository.existsByEmailInScope( emailAddress ) ) {
			throw(
				type    = "Auth.EmailAlreadyTaken",
				message = "The email [#emailAddress#] is already registered as a super admin.",
				extendedInfo = "email"
			);
		}

		// firmId is left unset — that absence is what makes this a super admin.
		var user = wirebox
			.getInstance( "User@core" )
			.setName( trim( arguments.name ) )
			.setEmail( emailAddress )
			.setPasswordHash( passwordService.hashPassword( arguments.password ) )
			.setStatus( arguments.status );

		return userRepository.create( user );
	}

	/**
	 * @throws Auth.UserNotFound
	 * @throws Auth.InvalidUser
	 */
	core.models.auth.User function updateUser(
		required numeric userId,
		string name,
		string email,
		string status
	){
		var user = requireUser( arguments.userId );

		if ( !isNull( arguments.name ) ) {
			user.setName( trim( arguments.name ) );
		}

		if ( !isNull( arguments.email ) ) {
			var emailAddress = normalizeEmail( arguments.email );

			if ( emailAddress != user.getEmail() ) {
				var taken = user.isSuperAdmin()
					? userRepository.existsByEmailInScope( emailAddress )
					: userRepository.existsByEmailInScope( emailAddress, user.getFirmId() );

				if ( taken ) {
					throw(
						type    = "Auth.EmailAlreadyTaken",
						message = "The email [#emailAddress#] is already registered in this scope.",
						extendedInfo = "email"
					);
				}
			}

			user.setEmail( emailAddress );
		}

		if ( !isNull( arguments.status ) ) {
			if ( !isValidStatus( arguments.status ) ) {
				throw(
					type    = "Auth.InvalidUser",
					message = "Unknown user status [#arguments.status#]. Expected `active` or `inactive`.",
					extendedInfo = "status"
				);
			}
			if ( arguments.status != "active" && user.isActive() ) {
				assertNotLastOwner( user );
			}
			user.setStatus( arguments.status );
		}

		validateUserInput( user.getName(), user.getEmail(), user.getStatus() );

		return userRepository.update( user );
	}

	/**
	 * Set a new password.
	 *
	 * @throws Auth.UserNotFound
	 * @throws Auth.WeakPassword
	 */
	function changePassword( required numeric userId, required string newPassword ){
		requireUser( arguments.userId );

		userRepository.updatePasswordHash(
			arguments.userId,
			passwordService.hashPassword( arguments.newPassword )
		);

		return this;
	}

	/**
	 * Confirm a password against a stored hash.
	 *
	 * This is the one piece of authentication Group 2 provides, and it stops
	 * here: no session, no cookie, no token. Establishing and carrying identity
	 * across requests belongs with routing and the API layer.
	 *
	 * An inactive user never verifies, regardless of the password.
	 */
	boolean function verifyPassword( required core.models.auth.User user, required string plainPassword ){
		if ( !arguments.user.isActive() ) {
			return false;
		}

		return passwordService.verify( arguments.plainPassword, arguments.user.getPasswordHash() );
	}

	/**
	 * @throws Auth.InvalidLastOwner when this is the firm's only active owner.
	 */
	function deactivateUser( required numeric userId ){
		var user = requireUser( arguments.userId );
		if ( user.isActive() ) {
			assertNotLastOwner( user );
		}
		return userRepository.update( user.setStatus( "inactive" ) );
	}

	function activateUser( required numeric userId ){
		var user = requireUser( arguments.userId );
		return userRepository.update( user.setStatus( "active" ) );
	}

	function deleteUser( required numeric userId ){
		requireUser( arguments.userId );
		userRepository.delete( arguments.userId );
		return this;
	}

	/* ---------------------------------------------------------------------
	 * Role assignment
	 * ------------------------------------------------------------------ */

	/**
	 * Give a user one of their own firm's roles.
	 *
	 * The database rejects a cross-tenant pairing through composite foreign
	 * keys; the checks here exist to produce a clear error rather than a
	 * constraint violation.
	 *
	 * @throws Auth.UserNotFound
	 * @throws Auth.RoleNotFound
	 * @throws Auth.SuperAdminRolesUnsupported
	 * @throws Auth.CrossTenantRoleAssignment
	 */
	function assignRole( required numeric userId, required numeric roleId ){
		var user = requireUser( arguments.userId );
		var role = roleRepository.findById( arguments.roleId );

		if ( isNull( role ) ) {
			throw( type = "Auth.RoleNotFound", message = "No role with id [#arguments.roleId#]." );
		}

		// A super admin already reaches everything; a role could only narrow
		// nothing, and they belong to no firm for the join to hang off.
		if ( user.isSuperAdmin() ) {
			throw(
				type    = "Auth.SuperAdminRolesUnsupported",
				message = "A super admin holds every permission and cannot be assigned firm roles."
			);
		}

		if ( role.getFirmId() != user.getFirmId() ) {
			throw(
				type    = "Auth.CrossTenantRoleAssignment",
				message = "Role [#arguments.roleId#] belongs to firm [#role.getFirmId()#], but user [#arguments.userId#] belongs to firm [#user.getFirmId()#]."
			);
		}

		roleRepository.assignRoleToUser( arguments.userId, arguments.roleId, user.getFirmId() );

		return this;
	}

	function removeRole( required numeric userId, required numeric roleId ){
		roleRepository.removeRoleFromUser( arguments.userId, arguments.roleId );
		return this;
	}

	/**
	 * Replace a user's roles with exactly this set, for the user admin screen.
	 *
	 * Every id is checked before anything changes, so a bad id leaves the
	 * user's roles as they were. A role of another firm is refused with the
	 * same error as one that does not exist, so ids cannot be probed.
	 *
	 * @throws Auth.UserNotFound
	 * @throws Auth.SuperAdminRolesUnsupported
	 * @throws Auth.InvalidRoleSelection when an id is not one of the firm's roles.
	 * @throws Auth.InvalidLastOwner     when it would leave the firm with no active owner.
	 */
	function setRoles( required numeric userId, required array roleIds ){
		var user = requireUser( arguments.userId );

		if ( user.isSuperAdmin() ) {
			throw(
				type    = "Auth.SuperAdminRolesUnsupported",
				message = "A super admin holds every permission and cannot be assigned firm roles."
			);
		}

		var wanted = resolveRoleSelection( user.getFirmId(), arguments.roleIds );

		var ownerSlug = variables.OWNER_SLUG;
		var current   = roleRepository.findRolesForUser( arguments.userId );
		var wantedIds = wanted.map( ( r ) => r.getId() );
		var currentIds = current.map( ( r ) => r.getId() );

		var losesOwner = current.some( ( r ) => r.getSlug() == ownerSlug )
			&& !wanted.some( ( r ) => r.getSlug() == ownerSlug );

		if ( losesOwner && user.isActive() ) {
			assertNotLastOwner( user );
		}

		for ( var held in current ) {
			if ( !wantedIds.find( held.getId() ) ) {
				roleRepository.removeRoleFromUser( arguments.userId, held.getId() );
			}
		}

		for ( var role in wanted ) {
			if ( !currentIds.find( role.getId() ) ) {
				roleRepository.assignRoleToUser( arguments.userId, role.getId(), user.getFirmId() );
			}
		}

		return this;
	}

	/**
	 * Turn a list of role ids sent by a client into the firm's roles, or
	 * refuse the lot. Public so a caller can check a selection before it
	 * creates the user the roles are for.
	 *
	 * @throws Auth.InvalidRoleSelection
	 */
	array function resolveRoleSelection( required numeric firmId, required array roleIds ){
		var resolved = [];

		for ( var id in arguments.roleIds ) {
			var role = ( isSimpleValue( id ) && isNumeric( id ) ) ? roleRepository.findById( val( id ) ) : javacast( "null", "" );

			if ( isNull( role ) || role.getFirmId() != arguments.firmId ) {
				throw(
					type    = "Auth.InvalidRoleSelection",
					message = "[#isSimpleValue( id ) ? id : '?'#] is not one of this firm's roles."
				);
			}

			resolved.append( role );
		}

		return resolved;
	}

	array function getRoles( required numeric userId ){
		return roleRepository.findRolesForUser( arguments.userId );
	}

	/* ---------------------------------------------------------------------
	 * Reads
	 * ------------------------------------------------------------------ */

	function getUserById( required numeric userId ){
		return userRepository.findById( arguments.userId );
	}

	/**
	 * Find a user by their login identifier within a firm.
	 */
	function getUserByEmailForFirm( required string email, required numeric firmId ){
		return userRepository.findByEmailForFirm( normalizeEmail( arguments.email ), arguments.firmId );
	}

	function getSuperAdminByEmail( required string email ){
		return userRepository.findSuperAdminByEmail( normalizeEmail( arguments.email ) );
	}

	array function getUsersForFirm(
		required numeric firmId,
		numeric limit  = 25,
		numeric offset = 0
	){
		return userRepository.findByFirmId( arguments.firmId, arguments.limit, arguments.offset );
	}

	numeric function countUsersForFirm( required numeric firmId ){
		return userRepository.countByFirmId( arguments.firmId );
	}

	array function getSuperAdmins(){
		return userRepository.findSuperAdmins();
	}

	/* ---------------------------------------------------------------------
	 * Helpers
	 * ------------------------------------------------------------------ */

	boolean function isValidStatus( required string status ){
		// `listFindNoCase` rather than a member call on an array literal.
		// ColdFusion 2025 parses `[ "a", "b" ].findNoCase( x )`; 2023 does not,
		// and fails to compile the whole component with an error pointing at
		// whatever follows rather than at the literal.
		return listFindNoCase( "active,inactive", arguments.status ) > 0;
	}

	/**
	 * Addresses are stored lower-cased and trimmed, so that lookups by email
	 * cannot miss on casing alone.
	 */
	string function normalizeEmail( required string email ){
		return lCase( trim( arguments.email ) );
	}

	boolean function isValidEmail( required string email ){
		return reFind( "^[^@\s]+@[^@\s.]+(\.[^@\s.]+)+$", arguments.email ) > 0;
	}

	/** Holds the firm's owner role. A super admin has no firm roles, so is not one. */
	boolean function isOwner( required core.models.auth.User user ){
		if ( arguments.user.isSuperAdmin() ) {
			return false;
		}

		var owner = roleRepository.findBySlugForFirm( variables.OWNER_SLUG, arguments.user.getFirmId() );

		return !isNull( owner ) && roleRepository.hasRoleAssignment( arguments.user.getId(), owner.getId() );
	}

	/**
	 * Refuse a change that would leave the user's firm with no active owner,
	 * which would leave nobody able to administer it.
	 */
	private function assertNotLastOwner( required core.models.auth.User user ){
		if ( arguments.user.isSuperAdmin() ) {
			return;
		}

		var owner = roleRepository.findBySlugForFirm( variables.OWNER_SLUG, arguments.user.getFirmId() );

		if ( isNull( owner ) || !roleRepository.hasRoleAssignment( arguments.user.getId(), owner.getId() ) ) {
			return;
		}

		if ( roleRepository.countUsersWithRole( owner.getId(), true, arguments.user.getId() ) == 0 ) {
			throw(
				type    = "Auth.InvalidLastOwner",
				message = "This is the firm's only active owner. Make someone else an owner first."
			);
		}
	}

	private function requireUser( required numeric userId ){
		var user = userRepository.findById( arguments.userId );

		if ( isNull( user ) ) {
			throw( type = "Auth.UserNotFound", message = "No user with id [#arguments.userId#]." );
		}

		return user;
	}

	private function validateUserInput(
		required string name,
		required string email,
		required string status
	){
		if ( !len( trim( arguments.name ) ) ) {
			throw( type = "Auth.InvalidUser", message = "A user requires a name.", extendedInfo = "name" );
		}

		if ( !isValidEmail( arguments.email ) ) {
			throw( type = "Auth.InvalidUser", message = "[#arguments.email#] is not a usable email address.", extendedInfo = "email" );
		}

		if ( !isValidStatus( arguments.status ) ) {
			throw(
				type    = "Auth.InvalidUser",
				message = "Unknown user status [#arguments.status#]. Expected `active` or `inactive`.",
				extendedInfo = "status"
			);
		}

		return this;
	}

}
