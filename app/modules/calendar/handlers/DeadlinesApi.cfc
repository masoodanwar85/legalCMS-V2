/**
 * Legal deadlines.
 *
 *     GET   /api/v1/deadlines[?matterId=&proceedingId=&status=&due=&unverified=&mine=&unassigned=&from=&to=&page=]
 *                                                 calendar.view
 *           status: open (default), met, vacated, all. due: overdue, week, month, reminders
 *     GET   /api/v1/deadlines/:id                 calendar.view     with its revisions
 *     POST  /api/v1/deadlines                     calendar.manage   { matterId, title, kind, dueOn, sourceType,
 *                                                                     sourceReference, dueTime?, timezone?, description?,
 *                                                                     proceedingId?, remindDaysBefore?, responsibleStaffId? }
 *     PATCH /api/v1/deadlines/:id                 calendar.manage   any of those but the date, version?
 *     POST  /api/v1/deadlines/:id/reschedule      calendar.manage   { dueOn, reason, dueTime?, timezone?, sourceReference?, version? }
 *     POST  /api/v1/deadlines/:id/verify          deadlines.verify  { version }  never by whoever set the date
 *     POST  /api/v1/deadlines/:id/complete        calendar.manage   { version? }  met
 *     POST  /api/v1/deadlines/:id/vacate          calendar.manage   { reason, version? }
 *     POST  /api/v1/deadlines/:id/reopen          calendar.manage   { reason, version? }
 *
 * A deadline is never deleted. On a matter behind a wall it answers 404.
 */
component extends="core.models.api.ApiHandler" {

	property name="deadlineService" inject="DeadlineService@calendar";

	variables.permissions = {
		"index"      : "calendar.view",
		"show"       : "calendar.view",
		"create"     : "calendar.manage",
		"update"     : "calendar.manage",
		"reschedule" : "calendar.manage",
		"verify"     : "deadlines.verify",
		"complete"   : "calendar.manage",
		"vacate"     : "calendar.manage",
		"reopen"     : "calendar.manage"
	};

	function index( event, rc, prc ){
		var firmId = prc.currentFirm.getId();
		var viewer = currentUser( prc );

		try {
			var page = readPage( rc, deadlineService.count( firmId, viewer, rc ) );

			return respondPaged( event, deadlineService.list( firmId, viewer, rc, page.perPage, page.offset ), page );
		} catch ( any e ) {
			return failFromException( event, e );
		}
	}

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such deadline." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId", "title", "kind", "dueOn", "sourceType", "sourceReference" ] ) ) {
			return;
		}

		try {
			var created = deadlineService.create( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "deadline", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such deadline." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = deadlineService.update( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "deadline", before.id, before, after );

		return respond( event = event, data = after );
	}

	function reschedule( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such deadline." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = deadlineService.reschedule( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "deadline", before.id, before, after );

		return respond( event = event, data = after );
	}

	function verify( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such deadline." );
		}

		// The verifier must have checked the version they are attesting to.
		if ( refuseMissing( event, rc, [ "version" ] ) || refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = deadlineService.verify( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "deadline", before.id, before, after );

		return respond( event = event, data = after );
	}

	function complete( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such deadline." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = deadlineService.complete( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "deadline", before.id, before, after );

		return respond( event = event, data = after );
	}

	function vacate( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such deadline." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = deadlineService.vacate( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "deadline", before.id, before, after );

		return respond( event = event, data = after );
	}

	function reopen( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such deadline." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = deadlineService.reopen( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "deadline", before.id, before, after );

		return respond( event = event, data = after );
	}

	private struct function currentUser( prc ){
		// What else this user may see, for the parts of the answer that belong to another permission.
		return {
			"id"   : prc.currentUser.getId(),
			"name" : prc.currentUser.getName(),
			"proceedingsView" : authorization.can( prc.currentUser, "proceedings.view", prc.currentFirm.getId() )
		};
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return deadlineService.get( prc.currentFirm.getId(), currentUser( prc ), val( rc.id ) );
	}

}
