/**
 * LegalCMS Reports Module (plan module F03, first part)
 *
 * Read-only reports across billing and matters, on screen and as Excel files:
 * unpaid bills by age, time per person, and matters by status.
 *
 * It has no tables and runs no queries: the numbers come from the services
 * that own them, which leave out matters behind an ethical wall. Nothing
 * depends on this module.
 */
component {

	this.title       = "LegalCMS Reports";
	this.author      = "LegalCMS";
	this.description = "Unpaid bills by age, time per person and matters by status.";
	this.version     = "0.1.0";

	this.cfmapping      = "reports";
	this.modelNamespace = "reports";
	this.autoMapModels  = true;

	this.entryPoint        = "";
	this.inheritEntryPoint = false;

	this.dependencies = [ "core", "clients", "matters", "billing" ];

	function configure(){
	}

	// `reports.money` opens the two reports about money. Owners hold it; staff
	// are deliberately not given it, so there is no `extendDefaultRole` here.
	// Matters by status needs only `matters.view`.
	function onLoad(){
		wirebox
			.getInstance( "ApiRouteRegistry@core" )
			.resource( name = "unpaid-bills-report", module = "reports", handler = "UnpaidBillsReportApi", only = "show", singular = true )
			.resource( name = "time-report", module = "reports", handler = "TimeReportApi", only = "show", singular = true )
			.resource( name = "matters-report", module = "reports", handler = "MattersReportApi", only = "show", singular = true );
	}

}
