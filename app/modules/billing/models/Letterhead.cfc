/** Who a printed page is from: the firm's name, ABN, and its first active office's address, phone and email. */
component singleton {

	property name="settingsService" inject="InvoiceSettingsService@billing";
	property name="offices"         inject="OfficeRepository@core";
	property name="firms"           inject="FirmService@core";

	/** @return { name, abn, lines }. The name is the legal name from the invoice details, else the firm's own. */
	struct function of( required numeric firmId ){
		var details = variables.settingsService.get( arguments.firmId );

		return {
			"name"  : len( details.legalName ) ? details.legalName : variables.firms.getFirmById( arguments.firmId ).getName(),
			"abn"   : details.abn,
			"lines" : officeLines( arguments.firmId )
		};
	}

	private array function officeLines( required numeric firmId ){
		for ( var office in variables.offices.listForFirm( arguments.firmId ) ) {
			if ( office.isActive ) {
				var town  = [ office.suburb, office.state, office.postcode ].filter( ( part ) => len( trim( part ) ) ).toList( " " );
				var lines = [ office.street, town, office.phone, office.email ];

				return lines.filter( ( line ) => len( trim( line ) ) );
			}
		}

		return [];
	}

}
