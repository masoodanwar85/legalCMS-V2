/**
 * Clauses: reusable wording a template pulls in with {{clause:<key>}}.
 *
 *     GET   /api/v1/clauses                documents.view
 *     GET   /api/v1/clauses/:id            documents.view    with every version, newest first
 *     POST  /api/v1/clauses                templates.manage  { clauseKey, name, body, category?, changeNote? }  version 1, a draft
 *     PATCH /api/v1/clauses/:id            templates.manage  name, category, isActive (any), version?  (the key never changes)
 *     POST  /api/v1/clauses/:id/draft      templates.manage  { body, changeNote?, draftVersion? }
 *     POST  /api/v1/clauses/:id/approve    templates.manage  { versionId, version? }  the draft
 *
 * A clause's text can use fields, conditions and lists, but not another clause.
 */
component extends="core.models.api.ApiHandler" {

	property name="templateService" inject="TemplateService@documents";

	variables.permissions = {
		"index"    : "documents.view",
		"show"     : "documents.view",
		"create"   : "templates.manage",
		"update"   : "templates.manage",
		"draft"    : "templates.manage",
		"approve"  : "templates.manage"
	};

	function index( event, rc, prc ){
		return respond( event = event, data = templateService.listClauses( prc.currentFirm.getId() ) );
	}

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such clause." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "clauseKey", "name", "body" ] ) ) {
			return;
		}

		try {
			var created = templateService.createClause( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "clause", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such clause." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = templateService.updateClause( prc.currentFirm.getId(), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "clause", before.id, before, after );

		return respond( event = event, data = after );
	}

	function draft( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such clause." );
		}

		if ( refuseMissing( event, rc, [ "body" ] ) ) {
			return;
		}

		try {
			var after = templateService.saveClauseDraft( prc.currentFirm.getId(), currentUser( prc ), before.id, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "clause", before.id, before, after );

		return respond( event = event, data = after );
	}

	function approve( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such clause." );
		}

		if ( refuseMissing( event, rc, [ "versionId" ] ) ) {
			return;
		}

		try {
			var after = templateService.approveClause( prc.currentFirm.getId(), currentUser( prc ), before.id, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "clause", before.id, before, after );

		return respond( event = event, data = after );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return templateService.getClause( prc.currentFirm.getId(), val( rc.id ) );
	}

}
