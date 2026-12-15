/**
 * The workflow module's scheduled work.
 *
 * Escalation runs every morning: open tasks whose escalation date has come
 * are escalated once, to the matter's supervisor (or else its responsible
 * person), with an entry on the matter's timeline. It is safe to run twice.
 */
component {

	function configure(){
		task( "workflow-escalate-tasks" )
			.call( () => getInstance( "TaskService@workflow" ).runEscalations( now() ) )
			.everyDayAt( "06:00" );
	}

}
