/**
 * The firm's files waiting for a malware scan: those stored while the
 * scanner was missing or down.
 *
 *     GET  /api/v1/file-scans          firm.settings.manage   { waiting }: how many
 *     POST /api/v1/file-scans/rescan   firm.settings.manage   { afterId? }: scan a batch of them again
 *
 * A rescan answers `{ clean, infected, failed, nextAfterId, done }` for one
 * batch; send `nextAfterId` back as `afterId` until `done`. Batches keep each
 * request short however many files are waiting. It answers 422 when the
 * scanner is not set up or not answering. Each file's earlier and new result
 * go in the change log.
 *
 * Counts only: no file names, so a matter's walls are not in play.
 */
component extends="core.models.api.ApiHandler" {

	property name="documentService" inject="DocumentService@documents";

	variables.permissions = {
		"index"  : "firm.settings.manage",
		"rescan" : "firm.settings.manage"
	};

	function index( event, rc, prc ){
		return respond( event = event, data = { "waiting" : documentService.countWaiting( prc.currentFirm.getId() ) } );
	}

	function rescan( event, rc, prc ){
		var afterId = structKeyExists( rc, "afterId" ) && isNumeric( rc.afterId ) ? max( 0, int( rc.afterId ) ) : 0;

		try {
			var result = documentService.rescanWaiting( prc.currentFirm.getId(), auditor( prc ), afterId );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		result[ "waiting" ] = documentService.countWaiting( prc.currentFirm.getId() );

		return respond( event = event, data = result );
	}

}
