/**
 * LegalCMS Billing Module (plan modules C01 to C04)
 *
 * Legal costs (rates, charging rules, estimates, disclosures, costs
 * agreements), time recording, disbursements, invoices, credit notes and
 * payments into the office account. Trust accounting is group 13.
 *
 * Depends on Core (staff), Setup (number sequences), Clients, Matters (walls,
 * timeline) and Documents (the document behind a disclosure, an agreement or
 * a receipt).
 */
component {

	this.title       = "LegalCMS Billing";
	this.author      = "LegalCMS";
	this.description = "Costs, time, disbursements, invoices and payments.";
	this.version     = "0.1.0";

	this.cfmapping      = "billing";
	this.modelNamespace = "billing";
	this.autoMapModels  = true;

	this.entryPoint        = "";
	this.inheritEntryPoint = false;

	this.dependencies = [ "core", "setup", "clients", "matters", "documents" ];

	function configure(){
		settings = {
			// GST is 10% under A New Tax System (Goods and Services Tax) Act 1999 (Cth) s 9-70.
			// A setting only so a change of rate is not a code change; each
			// invoice keeps the rate it was drafted with.
			"gstRatePercent"     : readNumber( "BILLING_GST_RATE", 10, 0, 100 ),
			// Six-minute units are a common practice, not a rule; a matter's
			// charging rule can set its own.
			"billingUnitMinutes" : int( readNumber( "BILLING_UNIT_MINUTES", 6, 1, 60 ) ),
			// The firm's own payment terms when an invoice gives no due date.
			"paymentTermsDays"   : int( readNumber( "BILLING_PAYMENT_TERMS_DAYS", 30, 0, 365 ) )
		};
	}

	function onLoad(){
		wirebox.getInstance( "ClosureCheckRegistry@matters" ).register( "BillingClosureCheck@billing" );

		wirebox
			.getInstance( "ChangeLogAccess@core" )
			.registerOpen( [ "billing_rate", "invoice_settings" ] )
			.registerMatterTypes( [ "charging_rule", "cost_agreement", "cost_disclosure", "cost_estimate", "disbursement", "time_entry", "timer", "invoice" ] );

		wirebox
			.getInstance( "ContactMergeRegistry@clients" )
			.pointsAtClient( table = "invoices", column = "bill_to_client_id", fixedWhen = "x.status <> 'draft'" )
			.pointsAtClient( table = "payments", column = "payer_client_id", fixedWhen = "1 = 1" );

		wirebox
			.getInstance( "ApiRouteRegistry@core" )
			.resource( name = "billing-rates", module = "billing", handler = "BillingRatesApi", only = "index,create" )
			.resource( name = "charging-rules", module = "billing", handler = "ChargingRulesApi", only = "index,create" )
			.resource( name = "cost-estimates", module = "billing", handler = "CostEstimatesApi", only = "index,create" )
			.resource( name = "cost-disclosures", module = "billing", handler = "CostDisclosuresApi", only = "index,create" )
			.resource(
				name          = "cost-agreements",
				module        = "billing",
				handler       = "CostAgreementsApi",
				only          = "index,show,create,update",
				memberActions = "sign"
			)
			.resource(
				name          = "time-entries",
				module        = "billing",
				handler       = "TimeEntriesApi",
				only          = "index,show,create,update",
				memberActions = "writeoff,adjust"
			)
			.resource( name = "timers", module = "billing", handler = "TimersApi", only = "index,create", memberActions = "stop" )
			.resource(
				name          = "disbursements",
				module        = "billing",
				handler       = "DisbursementsApi",
				only          = "index,show,create,update",
				memberActions = "writeoff,attach"
			)
			.resource(
				name          = "invoices",
				module        = "billing",
				handler       = "InvoicesApi",
				only          = "index,show,create,update,remove",
				memberActions = "charge,line,dropline,issue,credit,email"
			)
			.resource( name = "invoice-pdfs", module = "billing", handler = "InvoicePdfsApi", only = "show" )
			.resource( name = "invoice-email-drafts", module = "billing", handler = "InvoiceEmailDraftsApi", only = "show" )
			.resource( name = "invoice-email-files", module = "billing", handler = "InvoiceEmailFilesApi", only = "show" )
			.resource( name = "invoice-settings", module = "billing", handler = "InvoiceSettingsApi", singular = true )
			.resource(
				name          = "payments",
				module        = "billing",
				handler       = "PaymentsApi",
				only          = "index,show,create",
				memberActions = "allocate,reverse"
			)
			.resource( name = "invoice-totals", module = "billing", handler = "InvoiceTotalsApi", only = "index" )
			.resource( name = "matter-billing", module = "billing", handler = "MatterBillingApi", only = "show" );

		// Staff record time and disbursements and prepare drafts. Issuing,
		// payments and rates stay with the owner, who can grant them.
		wirebox
			.getInstance( "RoleService@core" )
			.extendDefaultRole( "staff", [ "billing.view", "billing.manage" ] );
	}

	/** A number from the environment within bounds, else the default. Empty counts as unset. */
	private numeric function readNumber( required string name, required numeric fallback, required numeric low, required numeric high ){
		var given = trim( getSystemSetting( arguments.name, "" ) );

		if ( !len( given ) || !isNumeric( given ) || given < arguments.low || given > arguments.high ) {
			return arguments.fallback;
		}

		return given;
	}

}
