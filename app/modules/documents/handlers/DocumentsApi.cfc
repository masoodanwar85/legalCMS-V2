/**
 * Documents of a matter.
 *
 *     GET   /api/v1/documents?matterId=           documents.view     the matter's documents, each with its latest version
 *     GET   /api/v1/documents/:id                 documents.view     with every version and its files, newest first
 *     POST  /api/v1/documents                     documents.manage   multipart: file, matterId, title, kind?, category?,
 *                                                                    description?, relatedDocumentId?, note?
 *     PATCH /api/v1/documents/:id                 documents.manage   title, kind, category, description, status,
 *                                                                    relatedDocumentId (any), version?
 *     POST  /api/v1/documents/:id/upload          documents.manage   multipart: file, note?   a new version
 *     POST  /api/v1/documents/:id/restore         documents.manage   { versionId, note? }     a new version copying it
 *     POST  /api/v1/documents/:id/approve         documents.approve  { versionId, sha256, note? }  never one's own version
 *
 * Files are downloaded through /api/v1/document-files/:id. A document is
 * never deleted. On a matter behind a wall it answers 404.
 */
component extends="core.models.api.ApiHandler" {

	property name="documentService" inject="DocumentService@documents";
	property name="fileStore"       inject="FileStore@documents";

	variables.permissions = {
		"index"   : "documents.view",
		"show"    : "documents.view",
		"create"  : "documents.manage",
		"update"  : "documents.manage",
		"upload"  : "documents.manage",
		"restore" : "documents.manage",
		"approve" : "documents.approve"
	};

	function index( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId" ] ) ) {
			return;
		}

		try {
			return respond( event = event, data = documentService.listForMatter( prc.currentFirm.getId(), currentUser( prc ), val( rc.matterId ) ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}
	}

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such document." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId", "title" ] ) ) {
			return;
		}

		var staged = stageUpload();

		if ( structKeyExists( staged, "problem" ) ) {
			return fail( event, 422, "invalid", staged.problem, { "file" : staged.problem } );
		}

		try {
			var created = documentService.create( prc.currentFirm.getId(), currentUser( prc ), rc, staged );
		} catch ( any e ) {
			return failFromException( event, e );
		} finally {
			fileStore.removeStaging( staged.folder );
		}

		recordChange( prc, "create", "document", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such document." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = documentService.update( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "document", before.id, before, after );

		return respond( event = event, data = after );
	}

	function upload( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such document." );
		}

		var staged = stageUpload();

		if ( structKeyExists( staged, "problem" ) ) {
			return fail( event, 422, "invalid", staged.problem, { "file" : staged.problem } );
		}

		try {
			var after = documentService.uploadVersion( prc.currentFirm.getId(), currentUser( prc ), before.id, rc, staged );
		} catch ( any e ) {
			return failFromException( event, e );
		} finally {
			fileStore.removeStaging( staged.folder );
		}

		recordChange( prc, "update", "document", before.id, before, after );

		return respond( event = event, data = after, statusCode = 201 );
	}

	function restore( event, rc, prc ){
		return act( event, rc, prc, "restore", [ "versionId" ] );
	}

	function approve( event, rc, prc ){
		return act( event, rc, prc, "approve", [ "versionId", "sha256" ] );
	}

	/* ------------------------------------------------------------ private */

	private function act( event, rc, prc, required string action, required array fields ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such document." );
		}

		if ( refuseMissing( event, rc, arguments.fields ) ) {
			return;
		}

		try {
			var after = arguments.action == "restore"
				? documentService.restore( prc.currentFirm.getId(), currentUser( prc ), before.id, rc )
				: documentService.approve( prc.currentFirm.getId(), currentUser( prc ), before.id, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "document", before.id, before, after );

		return respond( event = event, data = after, statusCode = arguments.action == "restore" ? 201 : 200 );
	}

	/**
	 * The uploaded `file` part, landed in a staging folder of this request's
	 * own and renamed `upload`, so neither another upload nor the uploader's
	 * file name is ever part of what is checked or scanned.
	 *
	 * @return { folder, path, clientFile }, or { problem } when there is no usable file
	 */
	private struct function stageUpload(){
		if ( !structKeyExists( form, "file" ) || !isSimpleValue( form.file ) || !len( form.file ) ) {
			return { "problem" : "Choose a file to upload." };
		}

		var folder = fileStore.newStagingDirectory();

		try {
			var landed = fileUpload( folder, "file", "", "makeunique" );
			var path   = folder & "/upload";

			fileMove( landed.serverDirectory & "/" & landed.serverFile, path );

			return { "folder" : folder, "path" : path, "clientFile" : landed.clientFile };
		} catch ( any e ) {
			fileStore.removeStaging( folder );
			log.warn( "An upload could not be received: #e.message#" );

			return { "problem" : "That file could not be received. Check its type and size, and try again." };
		}
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return documentService.get( prc.currentFirm.getId(), currentUser( prc ), val( rc.id ) );
	}

}
