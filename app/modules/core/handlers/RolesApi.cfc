/**
 * The firm's roles, for the role admin screen.
 *
 *     GET    /api/v1/roles        roles.view
 *     GET    /api/v1/roles/:id    roles.view
 *     POST   /api/v1/roles        roles.create   { name, description?, permissions? }
 *     PATCH  /api/v1/roles/:id    roles.update   { name?, description?, permissions? }
 *     DELETE /api/v1/roles/:id    roles.delete
 *
 * An update may send back the `version` it read; if the role has been saved
 * since, it answers 409 `stale` rather than overwriting that change.
 *
 * `permissions` is the full list of permission slugs the role should grant;
 * sending it replaces the set. The catalogue to choose from is
 * GET /api/v1/permissions.
 *
 * The owner role is `protected`: it cannot be deleted and its permissions
 * cannot be edited, because a firm without it has nobody who can administer
 * it. Another firm's role answers 404, like one that does not exist.
 */
component extends="core.models.api.ApiHandler" {

	property name="roles" inject="RoleService@core";

	variables.permissions = {
		"index"  : "roles.view",
		"show"   : "roles.view",
		"create" : "roles.create",
		"update" : "roles.update",
		"remove" : "roles.delete"
	};

	function index( event, rc, prc ){
		// A loop, not `.map()`: a closure calling this component's private
		// method is one more ACF scoping question than needed.
		var items = [];

		for ( var role in roles.getRolesForFirm( prc.currentFirm.getId() ) ) {
			items.append( present( role ) );
		}

		return respond( event = event, data = items );
	}

	function show( event, rc, prc ){
		var role = findInFirm( rc, prc );

		if ( isNull( role ) ) {
			return fail( event, 404, "not_found", "No such role." );
		}

		return respond( event = event, data = present( role ) );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "name" ] ) ) {
			return;
		}

		if ( structKeyExists( rc, "permissions" ) && !isArray( rc.permissions ) ) {
			return fail( event, 422, "invalid", "[permissions] must be an array of permission slugs.", { "permissions" : "Must be a list of permission slugs." } );
		}

		try {
			// One transaction, so an unknown permission slug does not leave an
			// empty role behind.
			transaction {
				var role = roles.createRole(
					firmId      = prc.currentFirm.getId(),
					name        = rc.name,
					description = structKeyExists( rc, "description" ) ? rc.description : ""
				);

				if ( structKeyExists( rc, "permissions" ) ) {
					roles.syncPermissions( role.getId(), rc.permissions );
				}
			}
		} catch ( any e ) {
			return refuse( event, e );
		}

		var after = present( role );

		recordChange( prc, "create", "role", role.getId(), {}, after );

		return respond( event = event, data = after, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var role = findInFirm( rc, prc );

		if ( isNull( role ) ) {
			return fail( event, 404, "not_found", "No such role." );
		}

		if ( refuseIfStale( event, rc, role.getVersion() ) ) {
			return;
		}

		if ( structKeyExists( rc, "permissions" ) && !isArray( rc.permissions ) ) {
			return fail( event, 422, "invalid", "[permissions] must be an array of permission slugs.", { "permissions" : "Must be a list of permission slugs." } );
		}

		var before  = present( role );
		var changes = { roleId : role.getId() };

		for ( var field in [ "name", "description" ] ) {
			if ( structKeyExists( rc, field ) ) {
				changes[ field ] = rc[ field ];
			}
		}

		try {
			transaction {
				var updated = roles.updateRole( argumentCollection = changes );

				if ( structKeyExists( rc, "permissions" ) ) {
					roles.syncPermissions( role.getId(), rc.permissions );
				}
			}
		} catch ( any e ) {
			return refuse( event, e );
		}

		var after = present( updated );

		recordChange( prc, "update", "role", updated.getId(), before, after );

		return respond( event = event, data = after );
	}

	function remove( event, rc, prc ){
		var role = findInFirm( rc, prc );

		if ( isNull( role ) ) {
			return fail( event, 404, "not_found", "No such role." );
		}

		var before = present( role );

		try {
			roles.deleteRole( role.getId() );
		} catch ( any e ) {
			return refuse( event, e );
		}

		recordChange( prc, "delete", "role", role.getId(), before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	/**
	 * An unknown slug in `permissions` is a bad value in the body, not a
	 * missing resource, so it is a 422 rather than the 404 the type implies.
	 */
	private function refuse( event, required any exception ){
		if ( ( arguments.exception.type ?: "" ) == "Auth.PermissionNotFound" ) {
			return fail( arguments.event, 422, "invalid", arguments.exception.message, { "permissions" : arguments.exception.message } );
		}

		return failFromException( arguments.event, arguments.exception );
	}

	/**
	 * A role as the API shows it: the memento, the permission slugs it grants,
	 * how many users hold it, and whether it is the protected owner role.
	 */
	private struct function present( required core.models.auth.Role role ){
		var memento = arguments.role.getMemento();

		memento[ "permissions" ] = roles.getPermissions( arguments.role.getId() );
		memento[ "userCount" ]   = javacast( "int", roles.countUsersWithRole( arguments.role.getId() ) );
		memento[ "protected" ]   = roles.isProtected( arguments.role );

		return memento;
	}

	private function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return;
		}

		var role = roles.getRoleById( val( rc.id ) );

		if ( isNull( role ) || role.getFirmId() != prc.currentFirm.getId() ) {
			return;
		}

		return role;
	}

}
