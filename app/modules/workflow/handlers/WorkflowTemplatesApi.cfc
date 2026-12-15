/**
 * Workflow templates.
 *
 *     GET    /api/v1/workflow-templates       tasks.view       each with its published and draft version ids
 *     GET    /api/v1/workflow-templates/:id   tasks.view       with its versions
 *     POST   /api/v1/workflow-templates       workflow.manage  { name, description?, matterTypeId? }  makes an empty first draft
 *     PATCH  /api/v1/workflow-templates/:id   workflow.manage  { name?, description?, matterTypeId?, isActive?, version? }
 *     DELETE /api/v1/workflow-templates/:id   workflow.manage  only if no matter has started it
 */
component extends="core.models.api.ApiHandler" {

	property name="setupService" inject="WorkflowSetupService@workflow";

	variables.permissions = {
		"index"  : "tasks.view",
		"show"   : "tasks.view",
		"create" : "workflow.manage",
		"update" : "workflow.manage",
		"remove" : "workflow.manage"
	};

	function index( event, rc, prc ){
		return respond( event = event, data = setupService.listTemplates( prc.currentFirm.getId() ) );
	}

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such workflow." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "name" ] ) ) {
			return;
		}

		try {
			var created = setupService.createTemplate( prc.currentFirm.getId(), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "workflow_template", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such workflow." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = setupService.updateTemplate( prc.currentFirm.getId(), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "workflow_template", after.id, before, after );

		return respond( event = event, data = after );
	}

	function remove( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such workflow." );
		}

		try {
			setupService.deleteTemplate( prc.currentFirm.getId(), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "workflow_template", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return setupService.getTemplate( prc.currentFirm.getId(), val( rc.id ) );
	}

}
