/**
 * Time entries.
 *
 *     GET   /api/v1/time-entries[?matterId=&staffId=&mine=&state=&from=&to=&page=]   billing.view
 *           state: unbilled, reserved (on a draft invoice), billed, written_off
 *     GET   /api/v1/time-entries/:id              billing.view    with its adjustments
 *     POST  /api/v1/time-entries                  billing.manage  { matterId, durationMinutes, description,
 *                                                                   workDate?, staffId?, chargeable? }
 *     PATCH /api/v1/time-entries/:id              billing.manage  any of those but the matter, version?  unbilled only
 *     POST  /api/v1/time-entries/:id/writeoff     billing.manage  { reason, version? }
 *     POST  /api/v1/time-entries/:id/adjust       billing.manage  { amountChange, reason, version }
 *
 * The rate and amount are fixed when the entry is recorded. An entry is never
 * deleted; one recorded in error is written off.
 */
component extends="billing.models.BillingHandler" {

	property name="timeService" inject="TimeService@billing";

	variables.permissions = {
		"index"    : "billing.view",
		"show"     : "billing.view",
		"create"   : "billing.manage",
		"update"   : "billing.manage",
		"writeOff" : "billing.manage",
		"adjust"   : "billing.manage"
	};

	function index( event, rc, prc ){
		var firmId = prc.currentFirm.getId();
		var viewer = currentUser( prc );

		try {
			var page = readPage( rc, timeService.count( firmId, viewer, rc ) );

			return respondPaged( event, timeService.list( firmId, viewer, rc, page.perPage, page.offset ), page );
		} catch ( any e ) {
			return failFromException( event, e );
		}
	}

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such time entry." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId", "durationMinutes", "description" ] ) ) {
			return;
		}

		return created( event, prc, "time_entry", () => timeService.create( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		return change( event, rc, prc, "time_entry", "No such time entry.", before, () => timeService.update(
			prc.currentFirm.getId(),
			currentUser( prc ),
			before.id,
			before.version,
			rc
		) );
	}

	function writeOff( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "reason" ] ) ) {
			return;
		}

		return change( event, rc, prc, "time_entry", "No such time entry.", before, () => timeService.writeOff(
			prc.currentFirm.getId(),
			currentUser( prc ),
			before.id,
			before.version,
			rc
		) );
	}

	function adjust( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "amountChange", "reason" ] ) ) {
			return;
		}

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "time_entry",
			missingMessage  = "No such time entry.",
			before          = before,
			work            = () => timeService.adjust( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

	private struct function findInFirm( rc, prc ){
		return timeService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );
	}

}
