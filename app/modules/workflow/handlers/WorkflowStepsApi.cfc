/**
 * Steps of a draft workflow version: each becomes a task when the workflow
 * starts on a matter.
 *
 *     POST   /api/v1/workflow-steps       workflow.manage  { workflowVersionId, title, stageId?, description?,
 *                                                            dueOffsetDays?, remindBeforeDays?, escalateAfterDays?,
 *                                                            assignRole?, needsApproval?, conditionFieldKey?,
 *                                                            conditionValue?, checklist?, sortOrder? }
 *     PATCH  /api/v1/workflow-steps/:id   workflow.manage  any of those, version?
 *     DELETE /api/v1/workflow-steps/:id   workflow.manage
 *
 * Only a draft's steps can change.
 */
component extends="core.models.api.ApiHandler" {

	property name="setupService" inject="WorkflowSetupService@workflow";

	variables.permissions = {
		"create" : "workflow.manage",
		"update" : "workflow.manage",
		"remove" : "workflow.manage"
	};

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "workflowVersionId", "title" ] ) ) {
			return;
		}

		try {
			var created = setupService.createStep( prc.currentFirm.getId(), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "workflow_step", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "Not found." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = setupService.updateStep( prc.currentFirm.getId(), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "workflow_step", after.id, before, after );

		return respond( event = event, data = after );
	}

	function remove( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "Not found." );
		}

		try {
			setupService.deleteStep( prc.currentFirm.getId(), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "workflow_step", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return setupService.getStep( prc.currentFirm.getId(), val( rc.id ) );
	}

}
