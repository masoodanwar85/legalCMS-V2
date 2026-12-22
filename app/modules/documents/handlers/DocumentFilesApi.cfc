/**
 * Downloading a document's file.
 *
 *     GET  /api/v1/document-files/:id          documents.view     the file's bytes, as an attachment
 *     POST /api/v1/document-files/:id/rescan   documents.manage   scan a file waiting for a scan again
 *
 * `:id` is a version file's id (from a document's `versions[].files[]`).
 * Another firm's file, or one on a matter behind a wall, answers 404, as for
 * one that does not exist. A file that failed the malware scan, or has not
 * passed it where unscanned files are not allowed, answers 422.
 *
 * A rescan is for a file stored while the scanner was missing or down
 * (`not_scanned`, `failed`). An infected or clean file answers 422, as does
 * a server with no scanner. The earlier result stays in the change log.
 *
 * Always an attachment, never shown inline, with `nosniff`: a PDF opened
 * inline can run script in some readers, and the API's origin must never
 * render a file.
 */
component extends="documents.models.UploadApiHandler" {

	property name="documentService" inject="DocumentService@documents";

	variables.permissions = {
		"show"   : "documents.view",
		"rescan" : "documents.manage"
	};

	function rescan( event, rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return fail( event, 404, "not_found", "No such file." );
		}

		try {
			var change = documentService.rescanFile(
				prc.currentFirm.getId(),
				{ "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() },
				val( rc.id )
			);
		} catch ( any e ) {
			return failFromException( event, e );
		}

		if ( change.isEmpty() ) {
			return fail( event, 404, "not_found", "No such file." );
		}

		recordChange( prc, "update", "stored_file", change.storedFileId, change.before, change.after );

		return respond( event = event, data = change.after );
	}

	function show( event, rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return fail( event, 404, "not_found", "No such file." );
		}

		try {
			var file = documentService.openFile(
				prc.currentFirm.getId(),
				{ "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() },
				val( rc.id )
			);
		} catch ( any e ) {
			return failFromException( event, e );
		}

		if ( file.isEmpty() ) {
			return fail( event, 404, "not_found", "No such file." );
		}

		return sendAttachment( event, file );
	}

}
