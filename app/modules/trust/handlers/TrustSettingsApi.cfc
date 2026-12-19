/**
 * How the firm runs its trust money.
 *
 *     GET /api/v1/trust-settings   trust.view
 *     PUT /api/v1/trust-settings   trust.manage  { soleAuthoriser }
 *
 * soleAuthoriser lets the person who prepared a payment authorise it too, for
 * a firm with one person who can. Off unless the firm turns it on.
 */
component extends="trust.models.TrustHandler" {

	property name="paymentService" inject="TrustPaymentService@trust";

	variables.permissions = {
		"show"   : "trust.view",
		"update" : "trust.manage"
	};

	function show( event, rc, prc ){
		return respond( event = event, data = paymentService.getSettings( prc.currentFirm.getId() ) );
	}

	function update( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "soleAuthoriser" ] ) ) {
			return;
		}

		var firmId = prc.currentFirm.getId();
		var before = paymentService.getSettings( firmId );
		var after  = {};

		try {
			after = paymentService.saveSettings( firmId, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "trust_settings", firmId, before, after );

		return respond( event = event, data = after );
	}

}
