/**
 * Downloading a firm export.
 *
 *     GET /api/v1/firm-export-files/:id   firm.export   the ZIP, as an attachment
 *
 * Only for the person who asked for the export, while it is ready. Anything
 * else (another firm's, someone else's, not finished, deleted) is a 404.
 * Each download is recorded in the change log.
 */
component extends="core.models.api.ApiHandler" {

	property name="exports" inject="FirmExportService@core";

	variables.permissions = { "show" : "firm.export" };

	function show( event, rc, prc ){
		var file = {};

		try {
			if ( structKeyExists( rc, "id" ) && isNumeric( rc.id ) ) {
				file = exports.fileFor( prc.currentFirm.getId(), prc.currentUser.getId(), val( rc.id ) );
			}
		} catch ( any e ) {
			return failFromException( event, e );
		}

		if ( file.isEmpty() ) {
			return fail( event, 404, "not_found", "No such export, or it is not yours to download." );
		}

		recordChange( prc, "download", "firm_export", val( rc.id ), {}, { "downloadedBy" : prc.currentUser.getId() } );

		event.setHTTPHeader( name = "Content-Disposition", value = "attachment; filename=""#file.name#""" );
		event.noLayout().noRender();

		cfcontent( file = file.path, type = "application/zip" );
	}

}
