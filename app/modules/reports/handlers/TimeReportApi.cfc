/**
 * Time recorded by each person, and what became of it.
 *
 *     GET /api/v1/time-report[?from=&to=&file=xlsx]   reports.money   this month so far, unless given dates
 *         { today, from, to, totals, people: [ { staffId, staffName, ...totals, matters: [ ... ] } ] }
 *
 * Adds up the entries `GET /time-entries?from=&to=` lists for this user.
 */
component extends="reports.models.ReportHandler" {

	variables.permissions = { "show" : "reports.money" };

	function show( event, rc, prc ){
		var firmId = prc.currentFirm.getId();
		var viewer = currentUser( prc );
		var input  = rc;

		return answer(
			event,
			rc,
			"time-per-person",
			() => reports.timePerPerson( firmId, viewer, input ),
			( report ) => workbooks.timePerPerson( report )
		);
	}

}
