/**
 * What an estate owns. Read them with GET /api/v1/estates/:id.
 *
 *     POST   /api/v1/estate-assets                estates.manage   { estateId, kind, description, reference?, inEstate?, ownershipNote? }
 *     PATCH  /api/v1/estate-assets/:id            estates.manage
 *     DELETE /api/v1/estate-assets/:id            estates.manage   until the estate account names it
 *     POST   /api/v1/estate-assets/:id/value      estates.manage   { valuedOn, amount, basis, source }
 *     POST   /api/v1/estate-assets/:id/transfer   estates.approve  { entitlementId, amount, journalDate, description?, reference? }
 *                                                                  header Idempotency-Key: a repeat answers 200 with the first
 */
component extends="estates.models.EstateJournalHandler" {

	property name="assetService" inject="EstateAssetService@estates";
	property name="journalService" inject="EstateJournalService@estates";

	variables.permissions = {
		"create"   : "estates.manage",
		"update"   : "estates.manage",
		"remove"   : "estates.manage",
		"value"    : "estates.manage",
		"transfer" : "estates.approve"
	};

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "estateId", "kind", "description" ] ) ) {
			return;
		}

		return created( event, prc, "estate_asset", () => assetService.createAsset( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

	function update( event, rc, prc ){
		var before = assetService.getAsset( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "estate_asset",
			missingMessage  = "No such asset.",
			before          = before,
			work            = () => assetService.updateAsset( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

	function remove( event, rc, prc ){
		var before = assetService.getAsset( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such asset." );
		}

		try {
			assetService.removeAsset( prc.currentFirm.getId(), currentUser( prc ), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "estate_asset", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	function value( event, rc, prc ){
		var before = assetService.getAsset( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "valuedOn", "amount", "basis", "source" ] ) ) {
			return;
		}

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "estate_asset",
			missingMessage  = "No such asset.",
			before          = before,
			work            = () => assetService.value( prc.currentFirm.getId(), currentUser( prc ), before.id, rc ),
			versionRequired = false
		);
	}

	function transfer( event, rc, prc ){
		var asset = assetService.getAsset( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		if ( asset.isEmpty() ) {
			return fail( event, 404, "not_found", "No such asset." );
		}

		if ( refuseMissing( event, rc, [ "entitlementId", "amount", "journalDate" ] ) ) {
			return;
		}

		var given = duplicate( rc );

		given[ "assetId" ] = asset.id;

		return posted( event, () => journalService.transfer( prc.currentFirm.getId(), currentUser( prc ), asset.estateId, given, idempotencyKey( event ), auditor( prc ) ) );
	}

}
