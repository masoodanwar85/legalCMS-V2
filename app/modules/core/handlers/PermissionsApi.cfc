/**
 * The permission catalogue a role is built from.
 *
 *     GET /api/v1/permissions    roles.view
 *
 * Global rather than per firm: permissions describe what the code can do, and
 * modules register them. A firm composes them into roles, so anyone who may see
 * roles may see what they are made of.
 */
component extends="core.models.api.ApiHandler" {

	property name="roles" inject="RoleService@core";

	variables.permissions = { "index" : "roles.view" };

	function index( event, rc, prc ){
		var items = roles.getAllPermissions().map( ( permission ) => {
			var memento = permission.getMemento();
			// The group a screen files it under: `firm.domains.manage` -> `firm`.
			memento[ "group" ] = listFirst( permission.getSlug(), "." );
			return memento;
		} );

		return respond( event = event, data = items );
	}

}
