/**
 * Generations: what one used, and running it again.
 *
 *     GET  /api/v1/generation-runs/:id              documents.view    the run with its snapshot
 *     POST /api/v1/generation-runs/:id/regenerate   documents.manage  { note? }  a new version of the same document
 *                                                                     from the same frozen text and values;
 *                                                                     `reproduced` says the .docx is byte for byte the same
 */
component extends="core.models.api.ApiHandler" {

	property name="templateService" inject="TemplateService@documents";

	variables.permissions = {
		"show"       : "documents.view",
		"regenerate" : "documents.manage"
	};

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such generation." );
		}

		return respond( event = event, data = found );
	}

	function regenerate( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such generation." );
		}

		try {
			var made = templateService.regenerate( prc.currentFirm.getId(), currentUser( prc ), before.id, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "generation_run", made.run.id, {}, made.run );
		recordChange( prc, "update", "document", made.document.id, {}, made.document );

		return respond( event = event, data = made, statusCode = 201 );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return templateService.getRun( prc.currentFirm.getId(), currentUser( prc ), val( rc.id ) );
	}

}
