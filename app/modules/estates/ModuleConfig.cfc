/**
 * LegalCMS Estates Module (plan modules E01 to E03)
 *
 * Wills and codicils, the safe custody register, and the estates of people
 * who have died: probate applications and grants, assets and debts, who is
 * entitled to what, distribution plans, and the estate's own double-entry
 * account.
 *
 * Estate money is not trust money: this module does not read or write the
 * trust module's tables. See docs/architecture/estates.md.
 *
 * Depends on Core, Clients (contacts), Matters (walls, timeline, legal
 * holds), Billing (money arithmetic, the Sydney date) and Documents (a will's
 * answers in a template, its signed original) and Calendar (a deadline to answer
 * the court).
 */
component {

	this.title       = "LegalCMS Estates";
	this.author      = "LegalCMS";
	this.description = "Wills, safe custody, probate and estate administration.";
	this.version     = "0.1.0";

	this.cfmapping      = "estates";
	this.modelNamespace = "estates";
	this.autoMapModels  = true;

	this.entryPoint        = "";
	this.inheritEntryPoint = false;

	this.dependencies = [ "core", "clients", "matters", "billing", "documents", "calendar" ];

	function configure(){
	}

	function onLoad(){
		wirebox.getInstance( "ClosureCheckRegistry@matters" ).register( "EstateClosureCheck@estates" );
		wirebox.getInstance( "MergeFields@documents" ).register( "will", wirebox.getInstance( "WillMergeFields@estates" ).catalogue() );

		wirebox
			.getInstance( "ChangeLogAccess@core" )
			.registerMatterTypes( [ "will", "custody_record" ] );

		wirebox
			.getInstance( "ContactMergeRegistry@clients" )
			.pointsAtContact( table = "estates", column = "contact_id" )
			.pointsAtContact( table = "estate_entitlements", column = "contact_id" )
			.pointsAtContact( table = "will_appointments", column = "contact_id" )
			.pointsAtContact( table = "will_gifts", column = "contact_id" )
			.pointsAtContact( table = "will_residue_shares", column = "contact_id" )
			.pointsAtClient( table = "wills", column = "client_id" );

		wirebox
			.getInstance( "ApiRouteRegistry@core" )
			.resource(
				name          = "wills",
				module        = "estates",
				handler       = "WillsApi",
				only          = "index,show,create,update",
				memberActions = "approve,redraft,sign,retire,generate,original"
			)
			.resource(
				name          = "custody-records",
				module        = "estates",
				handler       = "CustodyRecordsApi",
				only          = "index,show,create,update",
				memberActions = "release"
			)
			.resource(
				name          = "estates",
				module        = "estates",
				handler       = "EstatesApi",
				only          = "index,show,create,update",
				memberActions = "link,unlink"
			)
			.resource(
				name          = "probate-applications",
				module        = "estates",
				handler       = "ProbateApplicationsApi",
				only          = "create,update",
				memberActions = "lodge,decide"
			)
			.resource(
				name          = "probate-requisitions",
				module        = "estates",
				handler       = "ProbateRequisitionsApi",
				only          = "create,update",
				memberActions = "answer,deadline"
			)
			.resource( name = "probate-grants", module = "estates", handler = "ProbateGrantsApi", only = "create,update" )
			.resource(
				name          = "estate-assets",
				module        = "estates",
				handler       = "EstateAssetsApi",
				only          = "create,update,remove",
				memberActions = "value,transfer"
			)
			.resource( name = "estate-liabilities", module = "estates", handler = "EstateLiabilitiesApi", only = "create,update,remove" )
			.resource(
				name          = "estate-entitlements",
				module        = "estates",
				handler       = "EstateEntitlementsApi",
				only          = "create,update,remove",
				memberActions = "verify"
			)
			.resource(
				name          = "estate-distribution-plans",
				module        = "estates",
				handler       = "DistributionPlansApi",
				only          = "create,update",
				memberActions = "approve,discard"
			)
			.resource(
				name          = "estate-journals",
				module        = "estates",
				handler       = "EstateJournalsApi",
				only          = "create",
				memberActions = "reverse"
			)
			.resource( name = "estate-account-pdfs", module = "estates", handler = "EstateAccountPdfsApi", only = "show" );

		// Staff prepare; approving stays with the owner, who can grant it.
		wirebox
			.getInstance( "RoleService@core" )
			.extendDefaultRole( "staff", [ "estates.view", "estates.manage" ] );
	}

}
