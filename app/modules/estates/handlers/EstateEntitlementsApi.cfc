/**
 * Who is entitled to what from an estate. Read them with GET /api/v1/estates/:id.
 *
 *     POST   /api/v1/estate-entitlements              estates.manage   { estateId, contactId or beneficiaryName, entitlement, basis, sourceNote }
 *     PATCH  /api/v1/estate-entitlements/:id          estates.manage   takes the check away
 *     DELETE /api/v1/estate-entitlements/:id          estates.manage   until a plan or the account names it
 *     POST   /api/v1/estate-entitlements/:id/verify   estates.approve  { version }
 */
component extends="billing.models.BillingHandler" {

	property name="distributionService" inject="DistributionService@estates";

	variables.permissions = {
		"create" : "estates.manage",
		"update" : "estates.manage",
		"remove" : "estates.manage",
		"verify" : "estates.approve"
	};

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "estateId", "entitlement", "basis", "sourceNote" ] ) ) {
			return;
		}

		return created( event, prc, "estate_entitlement", () => distributionService.createEntitlement( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

	function update( event, rc, prc ){
		var before = distributionService.getEntitlement( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "estate_entitlement",
			missingMessage  = "No such beneficiary.",
			before          = before,
			work            = () => distributionService.updateEntitlement( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

	function remove( event, rc, prc ){
		var before = distributionService.getEntitlement( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such beneficiary." );
		}

		try {
			distributionService.removeEntitlement( prc.currentFirm.getId(), currentUser( prc ), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "estate_entitlement", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	function verify( event, rc, prc ){
		var before = distributionService.getEntitlement( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "estate_entitlement",
			missingMessage  = "No such beneficiary.",
			before          = before,
			work            = () => distributionService.verifyEntitlement( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version ),
			versionRequired = true
		);
	}

}
