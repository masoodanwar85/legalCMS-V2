/**
 * How many matters are open, on hold and closed.
 *
 *     GET /api/v1/matters-report[?by=lawyer|type|area|stage&file=xlsx]   matters.view   by lawyer, unless told
 *         { today, by, totals: { open, onHold, closed, total }, groups: [ { id, name, open, onHold, closed, total } ] }
 *
 * Counts the matters `GET /matters` lists for this user. The file also lists them.
 */
component extends="reports.models.ReportHandler" {

	variables.permissions = { "show" : "matters.view" };

	function show( event, rc, prc ){
		var firmId = prc.currentFirm.getId();
		var viewer = currentUser( prc );
		var input  = rc;

		return answer(
			event,
			rc,
			"matters-by-status",
			() => reports.mattersByStatus( firmId, viewer, input ),
			( report ) => workbooks.mattersByStatus( report, reports.everyMatter( firmId, viewer ) )
		);
	}

}
