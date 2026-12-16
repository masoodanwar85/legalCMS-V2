/**
 * The parties to a proceeding, and who represents them.
 *
 *     POST   /api/v1/proceeding-participants       proceedings.manage  { proceedingId, contactId, role, representedById?, isOurClient? }
 *     DELETE /api/v1/proceeding-participants/:id   proceedings.manage
 *
 * Create answers the proceeding.
 */
component extends="core.models.api.ApiHandler" {

	property name="proceedingService" inject="ProceedingService@calendar";

	variables.permissions = {
		"create" : "proceedings.manage",
		"remove" : "proceedings.manage"
	};

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "proceedingId", "contactId", "role" ] ) ) {
			return;
		}

		try {
			var proceeding = proceedingService.addParticipant( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "proceeding_participant", proceeding.id, {}, { "contactId" : rc.contactId, "role" : rc.role } );

		return respond( event = event, data = proceeding, statusCode = 201 );
	}

	function remove( event, rc, prc ){
		var firmId       = prc.currentFirm.getId();
		var proceedingId = structKeyExists( rc, "id" ) && isNumeric( rc.id ) ? proceedingService.linkProceeding( "proceeding_participants", firmId, currentUser( prc ), val( rc.id ) ) : 0;

		if ( proceedingId == 0 ) {
			return fail( event, 404, "not_found", "No such link." );
		}

		try {
			proceedingService.removeParticipant( firmId, currentUser( prc ), val( rc.id ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "proceeding_participant", val( rc.id ), { "proceedingId" : proceedingId }, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

}
