/**
 * The checklist on a task.
 *
 *     POST   /api/v1/task-checklists       tasks.manage  { taskId, label }
 *     PATCH  /api/v1/task-checklists/:id   tasks.manage  { label?, isDone?, version? }
 *     DELETE /api/v1/task-checklists/:id   tasks.manage
 *
 * A task cannot be completed while its checklist has items left.
 */
component extends="core.models.api.ApiHandler" {

	property name="taskService" inject="TaskService@workflow";

	variables.permissions = {
		"create" : "tasks.manage",
		"update" : "tasks.manage",
		"remove" : "tasks.manage"
	};

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "taskId", "label" ] ) ) {
			return;
		}

		try {
			var created = taskService.addItem( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "task_checklist", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such checklist item." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = taskService.updateItem( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "task_checklist", after.id, before, after );

		return respond( event = event, data = after );
	}

	function remove( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such checklist item." );
		}

		taskService.removeItem( prc.currentFirm.getId(), currentUser( prc ), before.id );
		recordChange( prc, "delete", "task_checklist", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return taskService.getItem( prc.currentFirm.getId(), currentUser( prc ), val( rc.id ) );
	}

}
