/**
 * A copy of all the firm's data, for the firm to keep or take elsewhere.
 *
 *     GET  /api/v1/firm-exports        firm.export   this firm's exports, newest first
 *     GET  /api/v1/firm-exports/:id    firm.export
 *     POST /api/v1/firm-exports        firm.export   start one; 202, built in the background
 *
 * The firm is always the one the request is for. The file is downloaded from
 * /api/v1/firm-export-files/:id, by the person who asked for it only.
 */
component extends="core.models.api.ApiHandler" {

	property name="exports" inject="FirmExportService@core";

	variables.permissions = {
		"index"  : "firm.export",
		"show"   : "firm.export",
		"create" : "firm.export"
	};

	function index( event, rc, prc ){
		return respond( event = event, data = exports.list( prc.currentFirm.getId(), prc.currentUser.getId() ) );
	}

	function show( event, rc, prc ){
		var found = structKeyExists( rc, "id" ) && isNumeric( rc.id )
			? exports.findForUser( prc.currentFirm.getId(), prc.currentUser.getId(), val( rc.id ) )
			: {};

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such export." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		try {
			var exportId = exports.start( prc.currentFirm.getId(), prc.currentUser.getId() );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		var created = exports.findForUser( prc.currentFirm.getId(), prc.currentUser.getId(), exportId );

		recordChange( prc, "create", "firm_export", exportId, {}, { "id" : exportId, "requestedBy" : prc.currentUser.getId() } );

		return respond( event = event, data = created, statusCode = 202 );
	}

}
