/**
 * Fee earners' hourly rates, each from a date.
 *
 *     GET  /api/v1/billing-rates[?staffId=]   billing.view    newest first per person
 *     POST /api/v1/billing-rates              billing.rates   { staffId, effectiveFrom, hourlyRate, note? }
 *
 * A rate is never edited or deleted: a new rate starts on a later date, and
 * time already recorded keeps the rate it was charged at.
 */
component extends="billing.models.BillingHandler" {

	property name="costsService" inject="CostsService@billing";

	variables.permissions = {
		"index"  : "billing.view",
		"create" : "billing.rates"
	};

	function index( event, rc, prc ){
		return read( event, () => costsService.listRates( prc.currentFirm.getId(), rc ) );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "staffId", "effectiveFrom", "hourlyRate" ] ) ) {
			return;
		}

		return created( event, prc, "billing_rate", () => costsService.createRate( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

}
