/**
 * Who does a task, and who approves it.
 *
 *     POST   /api/v1/task-assignments       tasks.manage  { taskId, staffId, role? }  assignee (default) or approver; answers with the task
 *     DELETE /api/v1/task-assignments/:id   tasks.manage
 *
 * Escalation contacts are added by the morning escalation run, not here.
 */
component extends="core.models.api.ApiHandler" {

	property name="taskService" inject="TaskService@workflow";

	variables.permissions = {
		"create" : "tasks.manage",
		"remove" : "tasks.manage"
	};

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "taskId", "staffId" ] ) ) {
			return;
		}

		try {
			var task = taskService.assign( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "task_assignment", task.id, {}, { "taskId" : task.id, "staffId" : val( rc.staffId ) } );

		return respond( event = event, data = task, statusCode = 201 );
	}

	function remove( event, rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return fail( event, 404, "not_found", "No such assignment." );
		}

		var taskId = taskService.assignmentTask( prc.currentFirm.getId(), currentUser( prc ), val( rc.id ) );

		if ( taskId == 0 ) {
			return fail( event, 404, "not_found", "No such assignment." );
		}

		taskService.unassign( prc.currentFirm.getId(), currentUser( prc ), val( rc.id ) );
		recordChange( prc, "delete", "task_assignment", val( rc.id ), { "taskId" : taskId }, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

}
