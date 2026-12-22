/**
 * The firm's own wording on its invoices: its name and ABN, the heading, how
 * to pay, and any closing text.
 *
 * All of it is the firm's to write. What a bill or a tax invoice must say by
 * law has not been verified for this product, so nothing here is required and
 * no legal wording is supplied: the heading is plain "Invoice" until the firm
 * chooses another.
 */
component singleton {

	property name="records"  inject="InvoiceSettingsRepository@billing";
	property name="contacts" inject="ContactService@clients";
	property name="reader"   inject="ValueReader@clients";

	variables.ERROR = "Billing.InvalidInvoiceSettings";

	/** The settings, empty with version 0 before the firm has saved any. */
	struct function get( required numeric firmId ){
		var found = variables.records.findForFirm( arguments.firmId );

		if ( found.isEmpty() ) {
			return {
				"id"             : 0,
				"version"        : javacast( "int", 0 ),
				"legalName"      : "",
				"abn"            : "",
				"heading"        : "",
				"paymentDetails" : "",
				"closingText"    : ""
			};
		}

		return found;
	}

	/**
	 * @version The version the change was made to; 0 for the first save.
	 * @input   legalName?, abn?, heading?, paymentDetails?, closingText?
	 */
	struct function save( required numeric firmId, required numeric version, required struct input ){
		var data = {};

		for ( var rule in [
			{ field : "legalName", max : 255 },
			{ field : "heading", max : 50 },
			{ field : "paymentDetails", max : 2000 },
			{ field : "closingText", max : 10000 }
		] ) {
			if ( structKeyExists( arguments.input, rule.field ) ) {
				data[ rule.field ] = reader.readText( arguments.input[ rule.field ], rule.field, rule.max, variables.ERROR );
			}
		}

		if ( structKeyExists( arguments.input, "abn" ) ) {
			data[ "abn" ] = reReplace( reader.readText( arguments.input.abn, "abn", 30, variables.ERROR ), "\s", "", "all" );

			if ( len( data.abn ) && !variables.contacts.isValidAbn( data.abn ) ) {
				throw( type = variables.ERROR, message = "That is not a valid ABN. Check the 11 digits.", extendedInfo = "abn" );
			}
		}

		var current = get( arguments.firmId );

		if ( current.id == 0 ) {
			try {
				return variables.records.insert( arguments.firmId, data );
			} catch ( "Records.AlreadyExists" e ) {
				throw( type = "Persistence.Stale", message = "Someone else saved these details just now. Reload and try again." );
			}
		}

		return variables.records.updateInFirm( arguments.firmId, current.id, arguments.version, data );
	}

}
