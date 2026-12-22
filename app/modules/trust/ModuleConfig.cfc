/**
 * LegalCMS Trust Module (plan module C05)
 *
 * General trust accounts, a ledger for each person for each matter,
 * receipts, payments and transfers with their written authorities,
 * reversals, monthly reconciliations and trust statements, under the Legal
 * Profession Uniform Law (NSW) Part 4.2 and the Uniform General Rules 2015
 * Part 4.2 as we read them. See docs/architecture/trust.md for what is not
 * built and why the system is not ready for live trust money.
 *
 * Depends on Core (staff, roles), Setup, Clients, Matters (walls, timeline),
 * Documents (the written authority) and Billing (money, the Sydney date,
 * and the invoice a costs withdrawal settles).
 */
component {

	this.title       = "LegalCMS Trust";
	this.author      = "LegalCMS";
	this.description = "Trust accounts, ledgers, receipts, payments, transfers and reconciliations.";
	this.version     = "0.1.0";

	this.cfmapping      = "trust";
	this.modelNamespace = "trust";
	this.autoMapModels  = true;

	this.entryPoint        = "";
	this.inheritEntryPoint = false;

	this.dependencies = [ "core", "setup", "clients", "matters", "documents", "billing" ];

	function configure(){
	}

	function onLoad(){
		wirebox.getInstance( "ClosureCheckRegistry@matters" ).register( "TrustClosureCheck@trust" );

		wirebox
			.getInstance( "ChangeLogAccess@core" )
			.registerOpen( [ "trust_account", "trust_holiday", "trust_settings" ] )
			.registerMatterTypes( [ "trust_ledger", "trust_payment_request" ] );

		wirebox
			.getInstance( "ContactMergeRegistry@clients" )
			.pointsAtClient( table = "trust_ledgers", column = "client_id", fixedWhen = "1 = 1" );

		wirebox
			.getInstance( "ApiRouteRegistry@core" )
			.resource(
				name          = "trust-accounts",
				module        = "trust",
				handler       = "TrustAccountsApi",
				only          = "index,show,create,update",
				memberActions = "close"
			)
			.resource(
				name          = "trust-ledgers",
				module        = "trust",
				handler       = "TrustLedgersApi",
				only          = "index,show,create",
				memberActions = "close"
			)
			.resource( name = "trust-receipts", module = "trust", handler = "TrustReceiptsApi", only = "create" )
			.resource(
				name          = "trust-payments",
				module        = "trust",
				handler       = "TrustPaymentsApi",
				only          = "index,show,create",
				memberActions = "authorise,reject"
			)
			.resource( name = "trust-transfers", module = "trust", handler = "TrustTransfersApi", only = "create" )
			.resource(
				name          = "trust-transactions",
				module        = "trust",
				handler       = "TrustTransactionsApi",
				only          = "index,show",
				memberActions = "reverse"
			)
			.resource(
				name          = "trust-authorities",
				module        = "trust",
				handler       = "TrustAuthoritiesApi",
				only          = "index,show,create",
				memberActions = "revoke"
			)
			.resource(
				name          = "trust-reconciliations",
				module        = "trust",
				handler       = "TrustReconciliationsApi",
				only          = "index,show,create",
				memberActions = "review"
			)
			.resource( name = "trust-settings", module = "trust", handler = "TrustSettingsApi", singular = true )
			.resource( name = "trust-holidays", module = "trust", handler = "TrustHolidaysApi", only = "index,create,remove" )
			.resource( name = "trust-deadlines", module = "trust", handler = "TrustDeadlinesApi", only = "index" )
			.resource( name = "trust-positions", module = "trust", handler = "TrustPositionsApi", only = "index" )
			.resource( name = "trust-statements", module = "trust", handler = "TrustStatementsApi", only = "index,create" )
			.resource( name = "trust-totals", module = "trust", handler = "TrustTotalsApi", only = "index" )
			.resource( name = "matter-trust", module = "trust", handler = "MatterTrustApi", only = "show" );

		// Staff may look at trust ledgers. Receipting, withdrawing,
		// reconciling and managing accounts stay with the owner, who grants
		// them to the people the firm authorises (Uniform General Rules r 43(2)).
		wirebox
			.getInstance( "RoleService@core" )
			.extendDefaultRole( "staff", [ "trust.view" ] );
	}

}
