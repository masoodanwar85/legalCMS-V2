/**
 * Document templates, and generating documents from them.
 *
 *     GET   /api/v1/document-templates[?active=true]   documents.view    meta.fields: the approved merge fields
 *     GET   /api/v1/document-templates/:id             documents.view    with every version, newest first
 *     POST  /api/v1/document-templates                 templates.manage  { name, body, category?, description?,
 *                                                                          documentKind?, changeNote? }  version 1, a draft
 *     PATCH /api/v1/document-templates/:id             templates.manage  name, category, description, documentKind,
 *                                                                          isActive (any), version?
 *     POST  /api/v1/document-templates/:id/draft       templates.manage  { body, changeNote?, draftVersion? }
 *     POST  /api/v1/document-templates/:id/approve     templates.manage  { versionId, version? }  the draft
 *     POST  /api/v1/document-templates/:id/generate    documents.manage  { matterId, documentId?, title?, category?,
 *                                                                          inputs?, note? }  a .docx and a PDF
 */
component extends="core.models.api.ApiHandler" {

	property name="templateService" inject="TemplateService@documents";
	property name="documentService" inject="DocumentService@documents";

	variables.permissions = {
		"index"    : "documents.view",
		"show"     : "documents.view",
		"create"   : "templates.manage",
		"update"   : "templates.manage",
		"draft"    : "templates.manage",
		"approve"  : "templates.manage",
		"generate" : "documents.manage"
	};

	function index( event, rc, prc ){
		var activeOnly = structKeyExists( rc, "active" ) && isBoolean( rc.active ) && rc.active;

		return respond(
			event = event,
			data  = templateService.listTemplates( prc.currentFirm.getId(), activeOnly ),
			meta  = { "fields" : templateService.catalogue() }
		);
	}

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such template." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "name", "body" ] ) ) {
			return;
		}

		try {
			var created = templateService.createTemplate( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "document_template", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such template." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = templateService.updateTemplate( prc.currentFirm.getId(), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "document_template", before.id, before, after );

		return respond( event = event, data = after );
	}

	function draft( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such template." );
		}

		if ( refuseMissing( event, rc, [ "body" ] ) ) {
			return;
		}

		try {
			var after = templateService.saveTemplateDraft( prc.currentFirm.getId(), currentUser( prc ), before.id, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "document_template", before.id, before, after );

		return respond( event = event, data = after );
	}

	function approve( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such template." );
		}

		if ( refuseMissing( event, rc, [ "versionId" ] ) ) {
			return;
		}

		try {
			var after = templateService.approveTemplate( prc.currentFirm.getId(), currentUser( prc ), before.id, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "document_template", before.id, before, after );

		return respond( event = event, data = after );
	}

	function generate( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such template." );
		}

		if ( refuseMissing( event, rc, [ "matterId" ] ) ) {
			return;
		}

		// The document as it was, when a version is added to an existing one.
		var documentBefore = structKeyExists( rc, "documentId" ) && isNumeric( rc.documentId ) && val( rc.documentId ) > 0
			? documentService.get( prc.currentFirm.getId(), currentUser( prc ), val( rc.documentId ) )
			: {};

		try {
			var made = templateService.generate( prc.currentFirm.getId(), currentUser( prc ), before.id, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "generation_run", made.run.id, {}, made.run );
		recordChange( prc, documentBefore.isEmpty() ? "create" : "update", "document", made.document.id, documentBefore, made.document );

		return respond( event = event, data = made, statusCode = 201 );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return templateService.getTemplate( prc.currentFirm.getId(), val( rc.id ) );
	}

}
