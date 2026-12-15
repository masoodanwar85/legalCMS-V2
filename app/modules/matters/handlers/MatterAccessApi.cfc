/**
 * Ethical walls.
 *
 *     GET    /api/v1/matter-access?matterId=   matters.walls
 *     POST   /api/v1/matter-access             matters.walls  { matterId, userId, access: allow | deny, reason? }
 *     DELETE /api/v1/matter-access/:id         matters.walls
 *
 * POST sets the user's access, replacing what they had, and answers with
 * the matter's list. Restricting a matter is POST /matters/:id/restrict.
 */
component extends="core.models.api.ApiHandler" {

	property name="walls" inject="MatterAccessService@matters";

	variables.permissions = {
		"index"  : "matters.walls",
		"create" : "matters.walls",
		"remove" : "matters.walls"
	};

	function index( event, rc, prc ){
		if ( !structKeyExists( rc, "matterId" ) || !isSimpleValue( rc.matterId ) || !reFind( "^[0-9]{1,18}$", rc.matterId ) ) {
			return fail( event, 422, "invalid", "[matterId] is required.", { "matterId" : "This field is required." } );
		}

		try {
			return respond( event = event, data = walls.listFor( prc.currentFirm.getId(), currentUser( prc ), val( rc.matterId ) ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId", "userId", "access" ] ) ) {
			return;
		}

		try {
			var entries = walls.put( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "matter_access", val( rc.matterId ), {}, { "userId" : val( rc.userId ), "access" : rc.access } );

		return respond( event = event, data = entries, statusCode = 201 );
	}

	function remove( event, rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return fail( event, 404, "not_found", "No such access entry." );
		}

		var before = walls.getEntry( prc.currentFirm.getId(), currentUser( prc ), val( rc.id ) );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such access entry." );
		}

		try {
			walls.remove( prc.currentFirm.getId(), currentUser( prc ), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "matter_access", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

}
