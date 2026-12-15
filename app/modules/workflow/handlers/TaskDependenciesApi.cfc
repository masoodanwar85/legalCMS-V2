/**
 * Tasks that wait for other tasks on the same matter.
 *
 *     POST   /api/v1/task-dependencies       tasks.manage  { taskId, dependsOnTaskId }  answers with the task; a loop is refused (422)
 *     DELETE /api/v1/task-dependencies/:id   tasks.manage
 *
 * A task cannot be completed while one it waits for is unfinished.
 */
component extends="core.models.api.ApiHandler" {

	property name="taskService" inject="TaskService@workflow";

	variables.permissions = {
		"create" : "tasks.manage",
		"remove" : "tasks.manage"
	};

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "taskId", "dependsOnTaskId" ] ) ) {
			return;
		}

		try {
			var task = taskService.addDependency( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "task_dependency", task.id, {}, { "taskId" : task.id, "dependsOnTaskId" : val( rc.dependsOnTaskId ) } );

		return respond( event = event, data = task, statusCode = 201 );
	}

	function remove( event, rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return fail( event, 404, "not_found", "No such dependency." );
		}

		var taskId = taskService.dependencyTask( prc.currentFirm.getId(), currentUser( prc ), val( rc.id ) );

		if ( taskId == 0 ) {
			return fail( event, 404, "not_found", "No such dependency." );
		}

		taskService.removeDependency( prc.currentFirm.getId(), currentUser( prc ), val( rc.id ) );
		recordChange( prc, "delete", "task_dependency", val( rc.id ), { "taskId" : taskId }, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

}
