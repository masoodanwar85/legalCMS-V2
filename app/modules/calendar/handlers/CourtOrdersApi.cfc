/**
 * Orders made in a proceeding.
 *
 *     GET    /api/v1/court-orders/:id   proceedings.view    with its obligations
 *     POST   /api/v1/court-orders       proceedings.manage  { proceedingId, madeOn, summary, hearingId?, kind?,
 *                                                             judicialOfficer?, orderText?, sourceReference? }
 *     PATCH  /api/v1/court-orders/:id   proceedings.manage  any of those but proceedingId, version?
 *     DELETE /api/v1/court-orders/:id   proceedings.manage  refused (409) once a deadline was made from it
 */
component extends="core.models.api.ApiHandler" {

	property name="proceedingService" inject="ProceedingService@calendar";

	variables.permissions = {
		"show"   : "proceedings.view",
		"create" : "proceedings.manage",
		"update" : "proceedings.manage",
		"remove" : "proceedings.manage"
	};

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such order." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "proceedingId", "madeOn", "summary" ] ) ) {
			return;
		}

		try {
			var created = proceedingService.createOrder( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "court_order", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such order." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = proceedingService.updateOrder( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "court_order", before.id, before, after );

		return respond( event = event, data = after );
	}

	function remove( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such order." );
		}

		try {
			proceedingService.removeOrder( prc.currentFirm.getId(), currentUser( prc ), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "court_order", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return proceedingService.getOrder( prc.currentFirm.getId(), currentUser( prc ), val( rc.id ) );
	}

}
