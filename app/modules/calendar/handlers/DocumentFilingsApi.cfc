/**
 * Documents filed with the court.
 *
 *     POST   /api/v1/document-filings       proceedings.manage  { proceedingId, documentTitle, filedBy?, filingMethod?,
 *                                                                 status?, lodgedOn?, acceptedOn?, courtReference?, notes? }
 *     PATCH  /api/v1/document-filings/:id   proceedings.manage  any of those but proceedingId, version?
 *     DELETE /api/v1/document-filings/:id   proceedings.manage
 */
component extends="core.models.api.ApiHandler" {

	property name="proceedingService" inject="ProceedingService@calendar";

	variables.permissions = {
		"create" : "proceedings.manage",
		"update" : "proceedings.manage",
		"remove" : "proceedings.manage"
	};

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "proceedingId", "documentTitle" ] ) ) {
			return;
		}

		try {
			var created = proceedingService.createFiling( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "document_filing", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such filing." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = proceedingService.updateFiling( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "document_filing", before.id, before, after );

		return respond( event = event, data = after );
	}

	function remove( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such filing." );
		}

		try {
			proceedingService.removeFiling( prc.currentFirm.getId(), currentUser( prc ), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "document_filing", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return proceedingService.getFiling( prc.currentFirm.getId(), currentUser( prc ), val( rc.id ) );
	}

}
