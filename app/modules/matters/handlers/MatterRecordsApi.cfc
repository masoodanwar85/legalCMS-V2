/**
 * Where matters stand for keeping: on hold, or closed and within, past or
 * without a retention period.
 *
 *     GET /api/v1/matter-records[?state=&page=]  matters.view  state: held, ended, keeping, permanent, no_period
 *     GET /api/v1/matter-records/:matterId       matters.view  one matter, with its legal holds
 */
component extends="core.models.api.ApiHandler" {

	property name="retentionService" inject="RetentionService@matters";

	variables.permissions = { "index" : "matters.view", "show" : "matters.view" };

	function index( event, rc, prc ){
		var firmId = prc.currentFirm.getId();
		var user   = { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };

		try {
			var page  = readPage( rc, retentionService.count( firmId, user, rc ) );
			var items = retentionService.list( firmId, user, rc, page.perPage, page.offset );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		return respondPaged( event, items, page );
	}

	function show( event, rc, prc ){
		try {
			var found = retentionService.forMatter(
				prc.currentFirm.getId(),
				{ "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() },
				reFind( "^[0-9]{1,18}$", rc.id ) ? val( rc.id ) : 0
			);
		} catch ( any e ) {
			return failFromException( event, e );
		}

		return respond( event = event, data = found );
	}

}
