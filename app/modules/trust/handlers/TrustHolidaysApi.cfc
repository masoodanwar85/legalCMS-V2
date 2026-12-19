/**
 * The days the firm does not count as working days, besides weekends.
 *
 *     GET    /api/v1/trust-holidays       trust.view
 *     POST   /api/v1/trust-holidays       trust.manage  { holidayOn, name }
 *     DELETE /api/v1/trust-holidays/:id   trust.manage
 */
component extends="trust.models.TrustHandler" {

	property name="workingDays" inject="WorkingDays@trust";

	variables.permissions = {
		"index"  : "trust.view",
		"create" : "trust.manage",
		"remove" : "trust.manage"
	};

	function index( event, rc, prc ){
		return respond( event = event, data = workingDays.listHolidays( prc.currentFirm.getId() ) );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "holidayOn", "name" ] ) ) {
			return;
		}

		return created( event, prc, "trust_holiday", () => workingDays.addHoliday( prc.currentFirm.getId(), rc ) );
	}

	function remove( event, rc, prc ){
		var before = workingDays.getHoliday( prc.currentFirm.getId(), routeId( rc ) );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such holiday." );
		}

		workingDays.removeHoliday( prc.currentFirm.getId(), before.id );
		recordChange( prc, "delete", "trust_holiday", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

}
