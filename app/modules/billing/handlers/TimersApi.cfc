/**
 * The signed-in fee earner's timer.
 *
 *     GET  /api/v1/timers               billing.manage  the running timer, or {} when none
 *     POST /api/v1/timers               billing.manage  { matterId, description? }  start; one at a time
 *     POST /api/v1/timers/:id/stop      billing.manage  { description?, chargeable? }  answers the time entry made
 *
 * A timer is the user's own: nobody starts, sees or stops another's.
 */
component extends="billing.models.BillingHandler" {

	property name="timeService" inject="TimeService@billing";

	variables.permissions = {
		"index"  : "billing.manage",
		"create" : "billing.manage",
		"stop"   : "billing.manage"
	};

	function index( event, rc, prc ){
		return respond( event = event, data = timeService.runningTimer( prc.currentFirm.getId(), currentUser( prc ) ) );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId" ] ) ) {
			return;
		}

		return created( event, prc, "timer", () => timeService.startTimer( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

	function stop( event, rc, prc ){
		return created( event, prc, "time_entry", () => timeService.stopTimer( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ), rc ) );
	}

}
