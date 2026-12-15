/**
 * Tasks.
 *
 *     GET   /api/v1/tasks[?matterId=&mine=&staffId=&status=&due=&escalated=&page=]   tasks.view
 *           status: active (default: open or awaiting approval), open, awaiting_approval, done, cancelled, all
 *           due: overdue, today, week, reminders
 *     GET   /api/v1/tasks/:id                 tasks.view     with assignees, dependencies and checklist
 *     POST  /api/v1/tasks                     tasks.manage   { matterId, title, description?, priority?, dueOn?,
 *                                                              remindOn?, escalateOn?, needsApproval?, assigneeStaffId? }
 *     PATCH /api/v1/tasks/:id                 tasks.manage   any of those but matterId, version?
 *     POST  /api/v1/tasks/:id/complete        tasks.manage   { version? }  done, or sent for approval
 *     POST  /api/v1/tasks/:id/approve         tasks.approve  { note?, version? }  never by whoever sent it
 *     POST  /api/v1/tasks/:id/reject          tasks.approve  { note, version? }   back to open
 *     POST  /api/v1/tasks/:id/reopen          tasks.manage   { version? }
 *     POST  /api/v1/tasks/:id/cancel          tasks.manage   { version? }
 *
 * A task on a matter behind a wall answers 404 to the walled-out user. Tasks
 * are cancelled, never deleted.
 */
component extends="core.models.api.ApiHandler" {

	property name="taskService" inject="TaskService@workflow";

	variables.permissions = {
		"index"    : "tasks.view",
		"show"     : "tasks.view",
		"create"   : "tasks.manage",
		"update"   : "tasks.manage",
		"complete" : "tasks.manage",
		"approve"  : "tasks.approve",
		"reject"   : "tasks.approve",
		"reopen"   : "tasks.manage",
		"cancel"   : "tasks.manage"
	};

	function index( event, rc, prc ){
		var firmId = prc.currentFirm.getId();
		var viewer = currentUser( prc );

		try {
			var page = readPage( rc, taskService.count( firmId, viewer, rc ) );

			return respondPaged( event, taskService.list( firmId, viewer, rc, page.perPage, page.offset ), page );
		} catch ( any e ) {
			return failFromException( event, e );
		}
	}

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such task." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId", "title" ] ) ) {
			return;
		}

		try {
			var created = taskService.create( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "task", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such task." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		// Switching approval on or off is for approvers: otherwise staff
		// could drop the approval a workflow step requires and mark it done.
		if ( structKeyExists( rc, "needsApproval" )
			&& ( isBoolean( rc.needsApproval ) && rc.needsApproval ) != before.needsApproval
			&& !authorization.can( prc.currentUser, "tasks.approve", prc.currentFirm.getId() ) ) {
			return fail( event, 403, "forbidden", "Only someone who can approve tasks can change whether a task needs approval." );
		}

		try {
			var after = taskService.update( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "task", after.id, before, after );

		return respond( event = event, data = after );
	}

	function complete( event, rc, prc ){
		act( event, rc, prc, "complete" );
	}

	function approve( event, rc, prc ){
		act( event, rc, prc, "approve" );
	}

	function reject( event, rc, prc ){
		act( event, rc, prc, "reject" );
	}

	function reopen( event, rc, prc ){
		act( event, rc, prc, "reopen" );
	}

	function cancel( event, rc, prc ){
		act( event, rc, prc, "cancel" );
	}

	/* ----------------------------------------------------------- internals */

	private function act( event, rc, prc, required string action ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such task." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		var firmId = prc.currentFirm.getId();
		var viewer = currentUser( prc );
		var after  = {};

		try {
			switch ( arguments.action ) {
				case "complete":
					after = taskService.complete( firmId, viewer, before.id, before.version );
					break;
				case "approve":
					after = taskService.approve( firmId, viewer, before.id, before.version, rc );
					break;
				case "reject":
					after = taskService.reject( firmId, viewer, before.id, before.version, rc );
					break;
				case "reopen":
					after = taskService.reopen( firmId, viewer, before.id, before.version );
					break;
				default:
					after = taskService.cancel( firmId, viewer, before.id, before.version );
			}
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "task", after.id, { "status" : before.status }, { "status" : after.status } );

		return respond( event = event, data = after );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return taskService.get( prc.currentFirm.getId(), currentUser( prc ), val( rc.id ) );
	}

}
