/**
 * The safe custody register: original documents the firm holds.
 *
 *     GET   /api/v1/custody-records[?q=&status=&matterId=&page=]   estates.view
 *     GET   /api/v1/custody-records/:id                            estates.view
 *     POST  /api/v1/custody-records               estates.manage  { matterId, kind, description, ownerName, location, receivedOn,
 *                                                                   receivedFrom, packetReference?, willId? }
 *     PATCH /api/v1/custody-records/:id           estates.manage  while held
 *     POST  /api/v1/custody-records/:id/release   estates.manage  { releasedOn, releasedTo, releaseAuthority, version }
 */
component extends="billing.models.BillingHandler" {

	property name="custodyService" inject="CustodyService@estates";

	variables.permissions = {
		"index"   : "estates.view",
		"show"    : "estates.view",
		"create"  : "estates.manage",
		"update"  : "estates.manage",
		"release" : "estates.manage"
	};

	function index( event, rc, prc ){
		var firmId = prc.currentFirm.getId();

		try {
			var page = readPage( rc, custodyService.count( firmId, currentUser( prc ), rc ) );

			return respondPaged( event, custodyService.list( firmId, currentUser( prc ), rc, page.perPage, page.offset ), page );
		} catch ( any e ) {
			return failFromException( event, e );
		}
	}

	function show( event, rc, prc ){
		var found = custodyService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such custody record." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId", "kind", "description", "ownerName", "location", "receivedOn", "receivedFrom" ] ) ) {
			return;
		}

		return created( event, prc, "custody_record", () => custodyService.create( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

	function update( event, rc, prc ){
		var before = custodyService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "custody_record",
			missingMessage  = "No such custody record.",
			before          = before,
			work            = () => custodyService.update( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

	function release( event, rc, prc ){
		var before = custodyService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "releasedOn", "releasedTo", "releaseAuthority" ] ) ) {
			return;
		}

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "custody_record",
			missingMessage  = "No such custody record.",
			before          = before,
			work            = () => custodyService.release( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

}
