/**
 * Documents served on other parties. Kept apart from filing.
 *
 *     POST   /api/v1/document-services       proceedings.manage  { proceedingId, documentTitle, serviceMethod, servedOn,
 *                                                                  servedOnId or servedOnName, filingId?, servedTime?,
 *                                                                  servedBy?, proofOfService?, notes? }
 *     PATCH  /api/v1/document-services/:id   proceedings.manage  any of those but proceedingId, version?
 *     DELETE /api/v1/document-services/:id   proceedings.manage
 */
component extends="core.models.api.ApiHandler" {

	property name="proceedingService" inject="ProceedingService@calendar";

	variables.permissions = {
		"create" : "proceedings.manage",
		"update" : "proceedings.manage",
		"remove" : "proceedings.manage"
	};

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "proceedingId", "documentTitle", "serviceMethod", "servedOn" ] ) ) {
			return;
		}

		try {
			var created = proceedingService.createService( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "document_service", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such service record." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = proceedingService.updateService( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "document_service", before.id, before, after );

		return respond( event = event, data = after );
	}

	function remove( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such service record." );
		}

		try {
			proceedingService.removeService( prc.currentFirm.getId(), currentUser( prc ), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "document_service", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return proceedingService.getService( prc.currentFirm.getId(), currentUser( prc ), val( rc.id ) );
	}

}
