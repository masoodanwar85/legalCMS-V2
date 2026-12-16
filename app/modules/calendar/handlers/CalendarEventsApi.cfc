/**
 * The firm's own events: appointments, meetings and conferences.
 *
 *     GET    /api/v1/calendar-events/:id   calendar.view
 *     POST   /api/v1/calendar-events       calendar.manage  { title, startsOn, kind?, matterId?, staffId?, description?,
 *                                                             location?, startsTime?, endsOn?, endsTime?, timezone? }
 *     PATCH  /api/v1/calendar-events/:id   calendar.manage  any of those, version?
 *     DELETE /api/v1/calendar-events/:id   calendar.manage
 *
 * The calendar itself is GET /api/v1/calendar (CalendarApi).
 */
component extends="core.models.api.ApiHandler" {

	property name="calendarService" inject="CalendarService@calendar";

	variables.permissions = {
		"show"   : "calendar.view",
		"create" : "calendar.manage",
		"update" : "calendar.manage",
		"remove" : "calendar.manage"
	};

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such event." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "title", "startsOn" ] ) ) {
			return;
		}

		try {
			var created = calendarService.create( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "calendar_event", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such event." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = calendarService.update( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "calendar_event", before.id, before, after );

		return respond( event = event, data = after );
	}

	function remove( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such event." );
		}

		try {
			calendarService.remove( prc.currentFirm.getId(), currentUser( prc ), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "calendar_event", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return calendarService.get( prc.currentFirm.getId(), currentUser( prc ), val( rc.id ) );
	}

}
