/**
 * Practising certificates and identity checks that need renewing, for the
 * signed-in person: what they are emailed about, for their dashboard.
 *
 *     GET /api/v1/renewals   any valid token
 *         [ { source, heading, title, when, context, path, overdue } ]
 *
 * Each source decides who its reminders are for (see ReminderRegistry), so
 * this takes no user id and shows nobody else's.
 */
component extends="core.models.api.ApiHandler" {

	property name="reminders" inject="ReminderEmailService@core";

	variables.permissions = { "index" : "$authenticated" };

	function index( event, rc, prc ){
		return respond( event = event, data = reminders.dashboardFor( prc.currentFirm, prc.currentUser ) );
	}

}
