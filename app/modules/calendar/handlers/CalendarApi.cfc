/**
 * The calendar: events, legal deadlines and hearings between two days.
 *
 *     GET /api/v1/calendar[?from=&to=&matterId=&mine=&unassigned=&kinds=]   calendar.view
 *         from, to: yyyy-mm-dd (default: today and four weeks on; at most 92 days)
 *         kinds: event, deadline, hearing (comma-separated; default all three)
 *         unassigned: only deadlines and hearings with nobody on them, on matters the user is responsible for;
 *                     an owner also gets those of matters with no responsible lawyer able to sign in
 *
 * Each item: { type, id, title, kind, date, time, endDate, endTime, timezone,
 * location, status, matterId, matterNumber, proceedingId, detail }. Dates
 * and times are local to the item's own time zone.
 *
 * Hearings need `proceedings.view` as well; without it they are left out.
 */
component extends="core.models.api.ApiHandler" {

	property name="calendarService" inject="CalendarService@calendar";

	variables.permissions = { "index" : "calendar.view" };

	function index( event, rc, prc ){
		var firmId = prc.currentFirm.getId();
		var user   = {
			"id"              : prc.currentUser.getId(),
			"name"            : prc.currentUser.getName(),
			// Hearings belong to proceedings.view; the service leaves them out without it.
			"proceedingsView" : authorization.can( prc.currentUser, "proceedings.view", firmId )
		};

		try {
			return respond( event = event, data = calendarService.between( firmId, user, rc ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}
	}

}
