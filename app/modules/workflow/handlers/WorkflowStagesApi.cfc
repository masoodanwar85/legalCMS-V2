/**
 * Stages of a draft workflow version.
 *
 *     POST   /api/v1/workflow-stages       workflow.manage  { workflowVersionId, name, sortOrder? }
 *     PATCH  /api/v1/workflow-stages/:id   workflow.manage  { name?, sortOrder?, version? }
 *     DELETE /api/v1/workflow-stages/:id   workflow.manage  its steps stay, with no stage
 *
 * Only a draft's stages can change.
 */
component extends="core.models.api.ApiHandler" {

	property name="setupService" inject="WorkflowSetupService@workflow";

	variables.permissions = {
		"create" : "workflow.manage",
		"update" : "workflow.manage",
		"remove" : "workflow.manage"
	};

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "workflowVersionId", "name" ] ) ) {
			return;
		}

		try {
			var created = setupService.createStage( prc.currentFirm.getId(), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "workflow_stage", created.id, {}, created );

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
			var after = setupService.updateStage( prc.currentFirm.getId(), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "workflow_stage", after.id, before, after );

		return respond( event = event, data = after );
	}

	function remove( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "Not found." );
		}

		try {
			setupService.deleteStage( prc.currentFirm.getId(), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "workflow_stage", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return setupService.getStage( prc.currentFirm.getId(), val( rc.id ) );
	}

}
