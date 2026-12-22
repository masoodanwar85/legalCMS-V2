/**
 * The estate's account as a PDF for its beneficiaries (E03.9), as it stands
 * today.
 *
 * - **Every total comes from one read of the entries that stand**, so the page
 *   always adds up. A reversed entry and its reversal cancel out, and neither
 *   is printed.
 * - **One beneficiary's copy names no other beneficiary**: what the others were
 *   given is one total.
 * - Left out: assets outside the estate, rejected debts, notes, references,
 *   and the reasons for holding money back.
 * - It is not a court or statutory form. What an account must show by law has
 *   not been verified for this product.
 */
component singleton {

	property name="estates"      inject="EstateService@estates";
	property name="ledger"       inject="EstateLedger@estates";
	property name="entitlements" inject="EstateEntitlementRepository@estates";
	property name="page"         inject="EstateAccountPage@estates";
	property name="letterhead"   inject="Letterhead@billing";
	property name="money"        inject="Money@billing";
	property name="clock"        inject="MatterClock@matters";
	property name="pdfWriter"    inject="PdfWriter@documents";
	property name="reader"       inject="ValueReader@clients";

	variables.ERROR = "Estates.InvalidAccount";

	/**
	 * @input entitlementId? Whose copy it is; without one it names every beneficiary
	 * @return `{ bytes, name }`, or {} when the estate is not there or not visible
	 */
	struct function pdf( required numeric firmId, required struct user, required numeric id, required struct input ){
		var account = statement( arguments.firmId, arguments.user, arguments.id, arguments.input );

		if ( account.isEmpty() ) {
			return {};
		}

		return {
			"bytes" : variables.pdfWriter.render( variables.page.html( account, variables.letterhead.of( arguments.firmId ) ) ),
			"name"  : reReplace( variables.page.titleOf( account ), "[^A-Za-z0-9 _-]", "-", "all" ) & ".pdf"
		};
	}

	/** What the PDF says, or {}. @input As for pdf() */
	struct function statement( required numeric firmId, required struct user, required numeric id, required struct input ){
		var estate = variables.estates.get( arguments.firmId, arguments.user, arguments.id );

		if ( estate.isEmpty() ) {
			return {};
		}

		var posted  = variables.ledger.standing( arguments.firmId, estate.id );
		var person  = readBeneficiary( arguments.firmId, estate.id, arguments.input );
		var debts   = variables.ledger.debtsOf( arguments.firmId, estate.id, posted );
		var reserve = "0.00";

		posted.sort( function( a, b ){
			var byDay = compare( a.journalDate, b.journalDate );

			return byDay != 0 ? byDay : sgn( a.journalNumber - b.journalNumber );
		} );

		for ( var plan in variables.ledger.plansOf( arguments.firmId, estate.id, posted ) ) {
			if ( plan.status == "approved" ) {
				reserve = plan.reserveAmount;
			}
		}

		var account = {
			"deceasedName" : estate.deceasedName,
			"dateOfDeath"  : estate.dateOfDeath,
			"asOf"         : variables.clock.today(),
			"preparedFor"  : person.isEmpty() ? "" : person.name,
			"assets"       : assetsIn( arguments.firmId, estate.id, posted ),
			"collected"    : ofKind( posted, "realisation" ),
			"income"       : ofKind( posted, "income" ),
			"expenses"     : ofKind( posted, "expense" ),
			"debtsPaid"    : ofKind( posted, "liability_payment" ),
			"paid"         : ofKind( posted, "distribution" ),
			"handedOver"   : ofKind( posted, "transfer_in_kind" ),
			"debtsOwed"    : debts.filter( ( d ) => !variables.money.isZero( d.outstanding ) ),
			"reserve"      : reserve
		};

		var totals = {};

		for ( var part in [ "collected", "income", "expenses", "debtsPaid", "paid", "handedOver" ] ) {
			totals[ part ] = variables.money.sum( account[ part ].map( ( j ) => j.amount ) );
		}

		totals[ "moneyIn" ]   = variables.money.add( totals.collected, totals.income );
		totals[ "moneyOut" ]  = variables.money.sum( [ totals.expenses, totals.debtsPaid, totals.paid ] );
		totals[ "inHand" ]    = variables.money.subtract( totals.moneyIn, totals.moneyOut );
		totals[ "debtsOwed" ] = variables.money.sum( account.debtsOwed.map( ( d ) => d.outstanding ) );
		totals[ "left" ]      = variables.money.subtract( variables.money.subtract( totals.inHand, totals.debtsOwed ), reserve );
		account[ "totals" ]   = totals;

		if ( !person.isEmpty() ) {
			for ( var given in [ "paid", "handedOver" ] ) {
				var own = account[ given ].filter( ( j ) => person.ids.find( val( j.entitlementId ) ) > 0 );

				account[ given ]            = own;
				account[ given & "Others" ] = variables.money.subtract( totals[ given ], variables.money.sum( own.map( ( j ) => j.amount ) ) );
			}
		}

		return account;
	}

	/* ----------------------------------------------------------- internals */

	/**
	 * Whose copy it is: `{ name, ids }`, or {} for everyone's. One contact can
	 * be entitled to several things. Two entries with the same typed name are
	 * not taken for one person.
	 */
	private struct function readBeneficiary( required numeric firmId, required numeric estateId, required struct input ){
		var given = reader.valueOf( arguments.input, "entitlementId" );

		if ( !len( given ) ) {
			return {};
		}

		var id     = reader.readId( given, "entitlementId", variables.ERROR );
		var all    = variables.entitlements.listForFirm( arguments.firmId, 0, 0, { "estate_id" : arguments.estateId } );
		var chosen = all.filter( ( e ) => e.id == id );

		if ( chosen.isEmpty() ) {
			throw( type = variables.ERROR, message = "Choose a beneficiary of this estate.", extendedInfo = "entitlementId" );
		}

		var match = chosen[ 1 ];
		var ids    = all
			.filter( ( e ) => e.id == match.id || ( val( e.contactId ) > 0 && val( e.contactId ) == val( match.contactId ) ) )
			.map( ( e ) => e.id );

		return { "name" : match.beneficiaryName, "ids" : ids };
	}

	private array function ofKind( required array posted, required string kind ){
		var wanted = arguments.kind;

		return arguments.posted.filter( ( j ) => j.kind == wanted );
	}

	/** The estate's own assets, each with the entry that sold it or handed it over, if any. */
	private array function assetsIn( required numeric firmId, required numeric estateId, required array posted ){
		var found = [];

		for ( var asset in variables.ledger.assetsOf( arguments.firmId, arguments.estateId, arguments.posted ) ) {
			if ( !asset.inEstate ) {
				continue;
			}

			var assetId = asset.id;
			var left    = arguments.posted.filter( ( j ) => val( j.assetId ) == assetId );

			found.append( {
				"description" : asset.description,
				"value"       : asset.value,
				"valuedOn"    : asset.valuations.isEmpty() ? "" : asset.valuations[ 1 ].valuedOn,
				"status"      : asset.status,
				"outcome"     : asset.outcome,
				"outcomeOn"   : left.isEmpty() ? "" : left[ 1 ].journalDate
			} );
		}

		return found;
	}

}
