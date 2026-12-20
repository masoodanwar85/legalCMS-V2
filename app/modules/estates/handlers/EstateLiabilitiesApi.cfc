/**
 * What an estate owes. Read them with GET /api/v1/estates/:id.
 *
 *     POST   /api/v1/estate-liabilities       estates.manage  { estateId, creditorName, description, amount, status?, note? }
 *     PATCH  /api/v1/estate-liabilities/:id   estates.manage  status is claimed, accepted or rejected (with a note)
 *     DELETE /api/v1/estate-liabilities/:id   estates.manage  until the estate account names it
 */
component extends="billing.models.BillingHandler" {

	property name="assetService" inject="EstateAssetService@estates";

	variables.permissions = {
		"create" : "estates.manage",
		"update" : "estates.manage",
		"remove" : "estates.manage"
	};

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "estateId", "creditorName", "description", "amount" ] ) ) {
			return;
		}

		return created( event, prc, "estate_liability", () => assetService.createLiability( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

	function update( event, rc, prc ){
		var before = assetService.getLiability( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "estate_liability",
			missingMessage  = "No such debt.",
			before          = before,
			work            = () => assetService.updateLiability( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

	function remove( event, rc, prc ){
		var before = assetService.getLiability( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such debt." );
		}

		try {
			assetService.removeLiability( prc.currentFirm.getId(), currentUser( prc ), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "estate_liability", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

}
