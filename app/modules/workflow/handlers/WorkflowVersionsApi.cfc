/**
 * Versions of a workflow template.
 *
 *     GET    /api/v1/workflow-versions/:id           tasks.view       with stages, steps and dependencies
 *     POST   /api/v1/workflow-versions               workflow.manage  { templateId }  a new draft, copied from the published version
 *     POST   /api/v1/workflow-versions/:id/publish   workflow.manage  { version? }   the draft becomes the version new workflows use
 *     DELETE /api/v1/workflow-versions/:id           workflow.manage  drafts only
 */
component extends="core.models.api.ApiHandler" {

	property name="setupService" inject="WorkflowSetupService@workflow";

	variables.permissions = {
		"show"    : "tasks.view",
		"create"  : "workflow.manage",
		"publish" : "workflow.manage",
		"remove"  : "workflow.manage"
	};

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such workflow version." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "templateId" ] ) ) {
			return;
		}

		try {
			var created = setupService.newDraft( prc.currentFirm.getId(), val( rc.templateId ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "workflow_version", created.id, {}, { "templateId" : created.templateId, "versionNumber" : created.versionNumber } );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function publish( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such workflow version." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = setupService.publish(
				prc.currentFirm.getId(),
				{ "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() },
				before.id,
				before.version
			);
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "workflow_version", after.id, { "status" : before.status }, { "status" : after.status } );

		return respond( event = event, data = after );
	}

	function remove( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such workflow version." );
		}

		try {
			setupService.deleteDraft( prc.currentFirm.getId(), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "workflow_version", before.id, { "status" : before.status }, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return setupService.getVersion( prc.currentFirm.getId(), val( rc.id ) );
	}

}
