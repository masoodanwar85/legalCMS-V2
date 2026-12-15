/**
 * Links between related matters.
 *
 *     POST   /api/v1/matter-relationships       matters.manage  { matterId, relatedMatterId, note? }
 *     DELETE /api/v1/matter-relationships/:id   matters.manage
 *
 * The matter must be visible to the caller: behind a wall, it is a 404.
 * POST answers with the matter's list as it now stands.
 */
component extends="core.models.api.ApiHandler" {

	property name="partsService" inject="MatterPartsService@matters";

	variables.permissions = {
		"create" : "matters.manage",
		"remove" : "matters.manage"
	};

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId", "relatedMatterId" ] ) ) {
			return;
		}

		try {
			var created = partsService.addRelated( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "matter_relationship", val( rc.matterId ), {}, { "matterId" : val( rc.matterId ) } );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function remove( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such link." );
		}

		try {
			partsService.removeRelated( prc.currentFirm.getId(), currentUser( prc ), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "matter_relationship", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return partsService.getLink( prc.currentFirm.getId(), currentUser( prc ), "matter_relationships", val( rc.id ) );
	}

}
