/**
 * Workflows started on matters.
 *
 *     GET  /api/v1/workflow-instances?matterId=      tasks.view    newest first
 *     GET  /api/v1/workflow-instances/:id            tasks.view
 *     POST /api/v1/workflow-instances                tasks.manage  { matterId, templateId, startOn? }  creates the tasks
 *     POST /api/v1/workflow-instances/:id/cancel     tasks.manage  { version? }  cancels its unfinished tasks
 *
 * A workflow on a matter behind a wall answers 404 to the walled-out user.
 */
component extends="core.models.api.ApiHandler" {

	property name="runService" inject="WorkflowRunService@workflow";

	variables.permissions = {
		"index"  : "tasks.view",
		"show"   : "tasks.view",
		"create" : "tasks.manage",
		"cancel" : "tasks.manage"
	};

	function index( event, rc, prc ){
		if ( !structKeyExists( rc, "matterId" ) || !isSimpleValue( rc.matterId ) || !reFind( "^[0-9]{1,18}$", rc.matterId ) ) {
			return fail( event, 422, "invalid", "[matterId] is required.", { "matterId" : "This field is required." } );
		}

		try {
			return respond( event = event, data = runService.listForMatter( prc.currentFirm.getId(), currentUser( prc ), val( rc.matterId ) ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}
	}

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such workflow." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId", "templateId" ] ) ) {
			return;
		}

		try {
			var created = runService.start( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "workflow_instance", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function cancel( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such workflow." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = runService.cancel( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "workflow_instance", after.id, before, after );

		return respond( event = event, data = after );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return runService.get( prc.currentFirm.getId(), currentUser( prc ), val( rc.id ) );
	}

}
