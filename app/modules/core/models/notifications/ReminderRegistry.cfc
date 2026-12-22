/**
 * Where feature modules offer reminders for Core to email. Core sends the
 * mail, keeps it to once, and honours each person's setting, but it cannot
 * know what a task or a deadline is without depending on the module, so a
 * module registers a source from its own `onLoad`:
 *
 *     wirebox.getInstance( "ReminderRegistry@core" )
 *         .register( "tasks", wirebox.getInstance( "TaskReminders@workflow" ) );
 *
 * A source has three methods:
 *
 *   string function heading()                 e.g. "Tasks", above its items
 *   string function permission()              the permission a person needs to
 *                                             be sent them, e.g. "tasks.view";
 *                                             "" when who it is for is enough
 *   array  function dueFor( firmId, today )   the firm's reminders due on that
 *                                             local day (`yyyy-mm-dd`):
 *       { key      : "task:12:2026-12-21"  unique, and names the date, so a
 *                                          new date reminds again
 *         userIds  : [ 4, 9 ]              who it is for; the source has
 *                                          already left out anyone its own
 *                                          rules hide the record from (walls)
 *         title    : "Draft the will"
 *         when     : "Due Wed 23 Dec 2026"
 *         context  : "M-0042 Will for Wren"  or ""
 *         path     : "/tasks/12"           in the web app
 *         overdue  : true }                 dashboard sources only
 */
component singleton {

	variables.sources   = [:];
	variables.dashboard = {};

	/** @onDashboard List its reminders on the dashboard too: for one with no page of its own. */
	function register( required string name, required any source, boolean onDashboard = false ){
		variables.sources[ arguments.name ]   = arguments.source;
		variables.dashboard[ arguments.name ] = arguments.onDashboard;

		return this;
	}

	/** Only the sources registered for the dashboard, in order. */
	struct function getDashboardSources(){
		var shown = [:];

		for ( var name in variables.sources ) {
			if ( variables.dashboard[ name ] ) {
				shown[ name ] = variables.sources[ name ];
			}
		}

		return shown;
	}

	/** In the order registered, so an email's sections keep their order. */
	struct function getSources(){
		return variables.sources;
	}

}
