/**
 * A matter's trust money at a glance: its ledgers and what they hold.
 *
 *     GET /api/v1/matter-trust/:id   trust.view   :id is the matter's id
 */
component extends="trust.models.TrustHandler" {

	property name="accountService" inject="TrustAccountService@trust";

	variables.permissions = {
		"show" : "trust.view"
	};

	function show( event, rc, prc ){
		return read( event, () => accountService.matterSummary( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) ) );
	}

}
