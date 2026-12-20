/**
 * How long the firm keeps closed files.
 *
 *     GET    /api/v1/retention-rules       setup.view
 *     GET    /api/v1/retention-rules/:id   setup.view
 *     POST   /api/v1/retention-rules       setup.manage  { matterTypeId?, years | permanent, source }
 *     PATCH  /api/v1/retention-rules/:id   setup.manage  { years | permanent, source, version? }
 *     DELETE /api/v1/retention-rules/:id   setup.manage
 */
component extends="core.models.api.ApiHandler" {

	property name="retentionService" inject="RetentionService@matters";

	variables.permissions = {
		"index"  : "setup.view",
		"show"   : "setup.view",
		"create" : "setup.manage",
		"update" : "setup.manage",
		"remove" : "setup.manage"
	};

	function index( event, rc, prc ){
		return respond( event = event, data = retentionService.listRules( prc.currentFirm.getId() ) );
	}

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "Not found." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "source" ] ) ) {
			return;
		}

		try {
			var created = retentionService.createRule( prc.currentFirm.getId(), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "retention_rule", created.id, {}, created );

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
			var after = retentionService.updateRule( prc.currentFirm.getId(), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "retention_rule", after.id, before, after );

		return respond( event = event, data = after );
	}

	function remove( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "Not found." );
		}

		try {
			retentionService.deleteRule( prc.currentFirm.getId(), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "retention_rule", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return retentionService.getRule( prc.currentFirm.getId(), val( rc.id ) );
	}

}
