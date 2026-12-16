/**
 * Hearings of a proceeding.
 *
 *     GET   /api/v1/hearings/:id           proceedings.view
 *     POST  /api/v1/hearings               proceedings.manage  { proceedingId, listedOn, kind?, listedTime?, timezone?,
 *                                                                location?, judicialOfficer?, appearingStaffId? }
 *     PATCH /api/v1/hearings/:id           proceedings.manage  details, status (listed or heard), outcome; never the date
 *     POST  /api/v1/hearings/:id/adjourn   proceedings.manage  { listedOn, reason, listedTime?, timezone?, kind?,
 *                                                                location?, judicialOfficer?, version? }
 *                                                              answers the new hearing; the old one is kept, adjourned
 *     POST  /api/v1/hearings/:id/vacate    proceedings.manage  { reason, version? }
 *
 * Adjourning moves no deadline.
 */
component extends="core.models.api.ApiHandler" {

	property name="proceedingService" inject="ProceedingService@calendar";

	variables.permissions = {
		"show"    : "proceedings.view",
		"create"  : "proceedings.manage",
		"update"  : "proceedings.manage",
		"adjourn" : "proceedings.manage",
		"vacate"  : "proceedings.manage"
	};

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such hearing." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "proceedingId", "listedOn" ] ) ) {
			return;
		}

		try {
			var created = proceedingService.createHearing( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "hearing", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such hearing." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = proceedingService.updateHearing( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "hearing", before.id, before, after );

		return respond( event = event, data = after );
	}

	function adjourn( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such hearing." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = proceedingService.adjourn( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		// Two writes: the old listing is now adjourned, and a new one is listed.
		recordChange( prc, "update", "hearing", before.id, before, proceedingService.getHearing( prc.currentFirm.getId(), currentUser( prc ), before.id ) );
		recordChange( prc, "create", "hearing", after.id, {}, after );

		return respond( event = event, data = after );
	}

	function vacate( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such hearing." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = proceedingService.vacateHearing( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "hearing", before.id, before, after );

		return respond( event = event, data = after );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return proceedingService.getHearing( prc.currentFirm.getId(), currentUser( prc ), val( rc.id ) );
	}

}
