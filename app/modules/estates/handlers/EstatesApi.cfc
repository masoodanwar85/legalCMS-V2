/**
 * Estates of people who have died.
 *
 *     GET   /api/v1/estates[?q=&matterId=&page=]   estates.view
 *     GET   /api/v1/estates/:id                    estates.view    with probate, assets, debts, beneficiaries, plans, the account and its summary
 *     POST  /api/v1/estates                        estates.manage  { matterId, contactId or deceasedName, dateOfDeath, lastAddress?,
 *                                                                    willBasis?, willDated?, willId?, note? }
 *     PATCH /api/v1/estates/:id                    estates.manage
 *     POST  /api/v1/estates/:id/link               estates.manage  { matterId }
 *     POST  /api/v1/estates/:id/unlink             estates.manage  { matterId }
 *
 * An estate that works on a matter hidden from the caller is a 404.
 */
component extends="billing.models.BillingHandler" {

	property name="estateService" inject="EstateService@estates";

	variables.permissions = {
		"index"  : "estates.view",
		"show"   : "estates.view",
		"create" : "estates.manage",
		"update" : "estates.manage",
		"link"   : "estates.manage",
		"unlink" : "estates.manage"
	};

	function index( event, rc, prc ){
		var firmId = prc.currentFirm.getId();

		try {
			var page = readPage( rc, estateService.count( firmId, currentUser( prc ), rc ) );

			return respondPaged( event, estateService.list( firmId, currentUser( prc ), rc, page.perPage, page.offset ), page );
		} catch ( any e ) {
			return failFromException( event, e );
		}
	}

	function show( event, rc, prc ){
		var found = estateService.getFull( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such estate." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId", "dateOfDeath" ] ) ) {
			return;
		}

		return created( event, prc, "estate", () => estateService.create( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

	function update( event, rc, prc ){
		var before = estateService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "estate",
			missingMessage  = "No such estate.",
			before          = before,
			work            = () => estateService.update( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

	function link( event, rc, prc ){
		var before = estateService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "matterId" ] ) ) {
			return;
		}

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "estate",
			missingMessage  = "No such estate.",
			before          = before,
			work            = () => estateService.link( prc.currentFirm.getId(), currentUser( prc ), before.id, rc ),
			versionRequired = false
		);
	}

	function unlink( event, rc, prc ){
		var before = estateService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "matterId" ] ) ) {
			return;
		}

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "estate",
			missingMessage  = "No such estate.",
			before          = before,
			work            = () => estateService.unlink( prc.currentFirm.getId(), currentUser( prc ), before.id, rc ),
			versionRequired = false
		);
	}

}
