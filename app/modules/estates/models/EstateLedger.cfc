/**
 * Where an estate stands, worked out from its journals every time and never
 * stored: what each asset became, what is still owed, what each beneficiary
 * has been paid, and how much may be paid out.
 *
 *     available = cash - debts still owed - the approved plan's reserve
 *
 * A debt counts until it is paid or rejected, so a claim nobody has decided
 * on holds money back. Joint assets and others outside the estate are listed
 * but never counted.
 */
component singleton {

	property name="assets"       inject="EstateAssetRepository@estates";
	property name="valuations"   inject="EstateValuationRepository@estates";
	property name="liabilities"  inject="EstateLiabilityRepository@estates";
	property name="plans"        inject="DistributionPlanRepository@estates";
	property name="lines"        inject="DistributionLineRepository@estates";
	property name="entitlements" inject="EstateEntitlementRepository@estates";
	property name="journals"     inject="EstateJournalRepository@estates";
	property name="money"        inject="Money@billing";

	/** The journals that still stand: neither reversed nor a reversal. */
	array function standing( required numeric firmId, required numeric estateId ){
		return variables.journals
			.listForFirm( arguments.firmId, 0, 0, { "estate_id" : arguments.estateId, "status" : "posted" } )
			.filter( ( j ) => !len( j.reversesId ) );
	}

	/** Each asset with its valuations (newest first), `value` (the newest) and `status`: held, realised or transferred. */
	array function assetsOf( required numeric firmId, required numeric estateId, array posted = standing( arguments.firmId, arguments.estateId ) ){
		var found = [];

		for ( var asset in variables.assets.listForFirm( arguments.firmId, 0, 0, { "estate_id" : arguments.estateId } ) ) {
			var newest = [];

			for ( var valuation in variables.valuations.listForFirm( arguments.firmId, 0, 0, { "asset_id" : asset.id } ) ) {
				newest.prepend( valuation );
			}

			asset[ "valuations" ] = newest;
			asset[ "value" ]      = newest.isEmpty() ? "" : newest[ 1 ].amount;
			asset[ "status" ]     = "held";
			asset[ "outcome" ]    = "";

			for ( var journal in arguments.posted ) {
				if ( val( journal.assetId ) == asset.id ) {
					asset.status  = journal.kind == "realisation" ? "realised" : "transferred";
					asset.outcome = journal.amount;
				}
			}

			found.append( asset );
		}

		return found;
	}

	/** Each debt with what has been paid and what is outstanding (nothing, once rejected). */
	array function debtsOf( required numeric firmId, required numeric estateId, array posted = standing( arguments.firmId, arguments.estateId ) ){
		var found = [];

		for ( var debt in variables.liabilities.listForFirm( arguments.firmId, 0, 0, { "estate_id" : arguments.estateId } ) ) {
			debt[ "paid" ]        = totalFor( arguments.posted, "liabilityId", debt.id );
			debt[ "outstanding" ] = debt.status == "rejected" ? "0.00" : variables.money.subtract( debt.amount, debt.paid );
			found.append( debt );
		}

		return found;
	}

	/** Each plan, newest first, with its lines: who, how much, paid and remaining. */
	array function plansOf( required numeric firmId, required numeric estateId, array posted = standing( arguments.firmId, arguments.estateId ) ){
		var found = [];
		var names = {};

		for ( var entitlement in variables.entitlements.listForFirm( arguments.firmId, 0, 0, { "estate_id" : arguments.estateId } ) ) {
			names[ toString( entitlement.id ) ] = entitlement.beneficiaryName;
		}

		for ( var plan in variables.plans.listForFirm( arguments.firmId, 0, 0, { "estate_id" : arguments.estateId } ) ) {
			plan[ "lines" ] = [];

			for ( var line in variables.lines.listForFirm( arguments.firmId, 0, 0, { "plan_id" : plan.id } ) ) {
				line[ "beneficiaryName" ] = names[ toString( line.entitlementId ) ];
				line[ "paid" ]            = totalFor( arguments.posted, "distributionLineId", line.id );
				line[ "remaining" ]       = plan.status == "approved" ? variables.money.subtract( line.amount, line.paid ) : "0.00";
				plan.lines.append( line );
			}

			plan[ "total" ] = variables.money.sum( plan.lines.map( ( l ) => l.amount ) );
			found.prepend( plan );
		}

		return found;
	}

	/** The estate's account at a glance. Amounts are text; income, realisations and payments are shown as positive. */
	struct function summaryOf( required numeric firmId, required numeric estateId, required array debts, required array plans ){
		var balances = variables.journals.balances( arguments.firmId, arguments.estateId );
		var owed     = variables.money.sum( arguments.debts.map( ( d ) => d.outstanding ) );
		var reserve  = "0.00";

		for ( var plan in arguments.plans ) {
			if ( plan.status == "approved" ) {
				reserve = plan.reserveAmount;
			}
		}

		return {
			"cash"          : balances.cash,
			"assets"        : variables.money.subtract( 0, balances.assets ),
			"income"        : variables.money.subtract( 0, balances.income ),
			"expenses"      : balances.expenses,
			"debtsPaid"     : balances.liabilities,
			"distributions" : balances.distributions,
			"debtsOwed"     : owed,
			"reserve"       : reserve,
			"available"     : availableFrom( balances.cash, owed, reserve )
		};
	}

	/** What may be paid to beneficiaries, read fresh. Call while holding the estate's row lock. @reserve what to hold back */
	string function available( required numeric firmId, required numeric estateId, required string reserve ){
		return availableFrom(
			variables.journals.balances( arguments.firmId, arguments.estateId ).cash,
			variables.money.sum( debtsOf( arguments.firmId, arguments.estateId ).map( ( d ) => d.outstanding ) ),
			arguments.reserve
		);
	}

	/** Can be less than nothing, when more is owed than is in hand. */
	private string function availableFrom( required string cash, required string owed, required string reserve ){
		return variables.money.subtract( variables.money.subtract( arguments.cash, arguments.owed ), arguments.reserve );
	}

	private string function totalFor( required array posted, required string key, required numeric id ){
		var amounts = [];

		for ( var journal in arguments.posted ) {
			if ( val( journal[ arguments.key ] ) == arguments.id ) {
				amounts.append( journal.amount );
			}
		}

		return variables.money.sum( amounts );
	}

}
