/** Open tasks and running workflows, for closing a matter. See ClosureCheckRegistry@matters. */
component singleton {

	property name="tasks"     inject="TaskRepository@workflow";
	property name="instances" inject="WorkflowInstanceRepository@workflow";

	array function check( required numeric firmId, required numeric matterId ){
		var openTasks = variables.tasks
			.forMatter( arguments.firmId, arguments.matterId )
			.filter( ( t ) => [ "open", "awaiting_approval" ].find( t.status ) > 0 )
			.map( ( t ) => t.id );
		var running = variables.instances
			.forMatter( arguments.firmId, arguments.matterId )
			.filter( ( i ) => i.status == "active" )
			.map( ( i ) => i.id );
		var unfinished = openTasks.len() + running.len() > 0;

		return [
			{
				"key"    : "tasks",
				"label"  : "Tasks and workflows",
				"result" : unfinished ? "attention" : "clear",
				"detail" : unfinished
					? "Tasks not finished: #openTasks.len()#. Workflows still running: #running.len()#."
					: "No open tasks or running workflows.",
				"state"  : hash( "#openTasks.sort( "numeric" ).toList()#|#running.sort( "numeric" ).toList()#" )
			}
		];
	}

}
