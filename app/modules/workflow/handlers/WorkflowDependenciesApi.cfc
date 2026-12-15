/**
 * Steps of a draft version that wait for other steps.
 *
 *     POST   /api/v1/workflow-dependencies       workflow.manage  { stepId, dependsOnStepId }  answers with the version
 *     DELETE /api/v1/workflow-dependencies/:id   workflow.manage
 *
 * A dependency that would close a loop is refused (422).
 */
component extends="core.models.api.ApiHandler" {

	property name="setupService" inject="WorkflowSetupService@workflow";

	variables.permissions = {
		"create" : "workflow.manage",
		"remove" : "workflow.manage"
	};

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "stepId", "dependsOnStepId" ] ) ) {
			return;
		}

		try {
			var version = setupService.addDependency( prc.currentFirm.getId(), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "workflow_dependency", val( rc.stepId ), {}, { "stepId" : val( rc.stepId ), "dependsOnStepId" : val( rc.dependsOnStepId ) } );

		return respond( event = event, data = version, statusCode = 201 );
	}

	function remove( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such dependency." );
		}

		try {
			setupService.removeDependency( prc.currentFirm.getId(), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "workflow_dependency", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return setupService.getDependency( prc.currentFirm.getId(), val( rc.id ) );
	}

}
