/**
 * What the firm prints on its invoices. One per firm.
 *
 *     GET   /api/v1/invoice-settings   billing.view
 *     PATCH /api/v1/invoice-settings   firm.settings.manage   { legalName?, abn?, heading?, paymentDetails?, closingText?, version }
 *
 * Changing it needs more than billing.manage: the bank account clients pay
 * into is in here.
 */
component extends="billing.models.BillingHandler" {

	property name="settingsService" inject="InvoiceSettingsService@billing";

	variables.permissions = {
		"show"   : "billing.view",
		"update" : "firm.settings.manage"
	};

	function show( event, rc, prc ){
		return respond( event = event, data = settingsService.get( prc.currentFirm.getId() ) );
	}

	function update( event, rc, prc ){
		var before = settingsService.get( prc.currentFirm.getId() );

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "invoice_settings",
			missingMessage  = "",
			before          = before,
			work            = () => settingsService.save( prc.currentFirm.getId(), before.version, rc ),
			versionRequired = true
		);
	}

}
