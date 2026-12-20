/**
 * Signed engagement letters and other evidence of a client's acceptance.
 *
 *     GET    /api/v1/engagement-documents?matterId=   documents.view    for every engagement of the matter
 *     POST   /api/v1/engagement-documents             documents.manage  { acceptanceId, documentId, documentVersionId? }
 *     DELETE /api/v1/engagement-documents/:id         documents.manage  409 while the matter is on a legal hold
 */
component extends="core.models.api.ApiHandler" {

	property name="evidenceService" inject="EngagementDocumentService@documents";

	variables.permissions = {
		"index"  : "documents.view",
		"create" : "documents.manage",
		"remove" : "documents.manage"
	};

	function index( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId" ] ) ) {
			return;
		}

		try {
			var found = evidenceService.listForMatter( prc.currentFirm.getId(), currentUser( prc ), val( rc.matterId ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "acceptanceId", "documentId" ] ) ) {
			return;
		}

		try {
			var created = evidenceService.attach( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "engagement_document", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function remove( event, rc, prc ){
		var id     = reFind( "^[0-9]{1,18}$", rc.id ) ? val( rc.id ) : 0;
		var before = evidenceService.get( prc.currentFirm.getId(), currentUser( prc ), id );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such attachment." );
		}

		try {
			evidenceService.detach( prc.currentFirm.getId(), currentUser( prc ), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "engagement_document", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

}
