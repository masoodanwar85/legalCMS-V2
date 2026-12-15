/**
 * Reporting groups of matters.
 *
 *     GET    /api/v1/matter-groups       setup.view
 *     GET    /api/v1/matter-groups/:id   setup.view
 *     POST   /api/v1/matter-groups       setup.manage
 *     PATCH  /api/v1/matter-groups/:id   setup.manage  { ..., version? }
 *     DELETE /api/v1/matter-groups/:id   setup.manage
 */
component extends="core.models.api.ApiHandler" {

	property name="setupService" inject="MatterSetupService@matters";

	variables.permissions = {
		"index"  : "setup.view",
		"show"   : "setup.view",
		"create" : "setup.manage",
		"update" : "setup.manage",
		"remove" : "setup.manage"
	};

	function index( event, rc, prc ){
		return respond( event = event, data = setupService.listGroups( prc.currentFirm.getId() ) );
	}

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "Not found." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "name" ] ) ) {
			return;
		}

		try {
			var created = setupService.createGroup( prc.currentFirm.getId(), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "matter_group", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "Not found." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = setupService.updateGroup( prc.currentFirm.getId(), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "matter_group", after.id, before, after );

		return respond( event = event, data = after );
	}

	function remove( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "Not found." );
		}

		try {
			setupService.deleteGroup( prc.currentFirm.getId(), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "matter_group", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return setupService.getGroup( prc.currentFirm.getId(), val( rc.id ) );
	}

}
