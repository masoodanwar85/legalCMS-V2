/**
 * Custom fields for matters (a field with values can only be deactivated).
 *
 *     GET    /api/v1/matter-custom-fields       setup.view
 *     GET    /api/v1/matter-custom-fields/:id   setup.view
 *     POST   /api/v1/matter-custom-fields       setup.manage
 *     PATCH  /api/v1/matter-custom-fields/:id   setup.manage  { ..., version? }
 *     DELETE /api/v1/matter-custom-fields/:id   setup.manage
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
		return respond( event = event, data = setupService.listFields( prc.currentFirm.getId() ) );
	}

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "Not found." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "fieldKey", "label", "fieldType" ] ) ) {
			return;
		}

		try {
			var created = setupService.createField( prc.currentFirm.getId(), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "matter_custom_field", created.id, {}, created );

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
			var after = setupService.updateField( prc.currentFirm.getId(), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "matter_custom_field", after.id, before, after );

		return respond( event = event, data = after );
	}

	function remove( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "Not found." );
		}

		try {
			setupService.deleteField( prc.currentFirm.getId(), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "matter_custom_field", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return setupService.getField( prc.currentFirm.getId(), val( rc.id ) );
	}

}
