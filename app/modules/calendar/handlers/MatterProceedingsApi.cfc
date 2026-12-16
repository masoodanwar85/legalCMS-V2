/**
 * Which matters a proceeding belongs to.
 *
 *     POST   /api/v1/matter-proceedings       proceedings.manage  { proceedingId, matterId, note? }  answers the proceeding
 *     DELETE /api/v1/matter-proceedings/:id   proceedings.manage  refused (422) for its last matter
 */
component extends="core.models.api.ApiHandler" {

	property name="proceedingService" inject="ProceedingService@calendar";

	variables.permissions = {
		"create" : "proceedings.manage",
		"remove" : "proceedings.manage"
	};

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "proceedingId", "matterId" ] ) ) {
			return;
		}

		try {
			var proceeding = proceedingService.linkMatter( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "matter_proceeding", proceeding.id, {}, { "matterId" : rc.matterId } );

		return respond( event = event, data = proceeding, statusCode = 201 );
	}

	function remove( event, rc, prc ){
		var firmId       = prc.currentFirm.getId();
		var proceedingId = structKeyExists( rc, "id" ) && isNumeric( rc.id ) ? proceedingService.linkProceeding( "matter_proceedings", firmId, currentUser( prc ), val( rc.id ) ) : 0;

		if ( proceedingId == 0 ) {
			return fail( event, 404, "not_found", "No such link." );
		}

		try {
			proceedingService.unlinkMatter( firmId, currentUser( prc ), val( rc.id ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "matter_proceeding", val( rc.id ), { "proceedingId" : proceedingId }, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

}
