/**
 * What a court order requires, each with the page it comes from.
 *
 *     POST   /api/v1/court-order-obligations                proceedings.manage  { courtOrderId, description, pageReference,
 *                                                                                 obligedParty?, dueOn?, dueTime?, timezone? }
 *     PATCH  /api/v1/court-order-obligations/:id            proceedings.manage  any of those, version?; clears verification
 *     DELETE /api/v1/court-order-obligations/:id            proceedings.manage
 *     POST   /api/v1/court-order-obligations/:id/verify     deadlines.verify    { version }  never by whoever recorded it
 *     POST   /api/v1/court-order-obligations/:id/schedule   calendar.manage     { matterId?, version }  makes the deadline
 *
 * Once a deadline is made from it, an obligation no longer changes: the
 * deadline does, with a reason.
 */
component extends="core.models.api.ApiHandler" {

	property name="proceedingService" inject="ProceedingService@calendar";
	property name="deadlineService"   inject="DeadlineService@calendar";

	variables.permissions = {
		"create"   : "proceedings.manage",
		"update"   : "proceedings.manage",
		"remove"   : "proceedings.manage",
		"verify"   : "deadlines.verify",
		"schedule" : "calendar.manage"
	};

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "courtOrderId", "description", "pageReference" ] ) ) {
			return;
		}

		try {
			var created = proceedingService.createObligation( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "court_order_obligation", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such obligation." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = proceedingService.updateObligation( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "court_order_obligation", before.id, before, after );

		return respond( event = event, data = after );
	}

	function remove( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such obligation." );
		}

		try {
			proceedingService.removeObligation( prc.currentFirm.getId(), currentUser( prc ), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "court_order_obligation", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	function verify( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such obligation." );
		}

		// The verifier must have checked the version they are attesting to.
		if ( refuseMissing( event, rc, [ "version" ] ) || refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = proceedingService.verifyObligation( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "court_order_obligation", before.id, before, after );

		return respond( event = event, data = after );
	}

	function schedule( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such obligation." );
		}

		if ( refuseMissing( event, rc, [ "version" ] ) || refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = proceedingService.scheduleObligation( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "court_order_obligation", before.id, before, after );

		// The deadline it made is a write of its own.
		if ( len( after.deadlineId ) ) {
			var made = deadlineService.get( prc.currentFirm.getId(), currentUser( prc ), after.deadlineId );

			recordChange( prc, "create", "deadline", after.deadlineId, {}, made );
		}

		return respond( event = event, data = after );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return proceedingService.getObligation( prc.currentFirm.getId(), currentUser( prc ), val( rc.id ) );
	}

}
