/**
 * An estate's account laid out for printing, as HTML for
 * `PdfWriter@documents`. Every value is escaped. It says only what the
 * records hold, and adds no wording about the law.
 */
component singleton extends="billing.models.PrintedPage" {

	/**
	 * @account As `EstateAccountPrint.statement()` gives it
	 * @from    The firm, as `Letterhead.of()` gives it
	 */
	string function html( required struct account, required struct from ){
		var one    = arguments.account;
		var totals = one.totals;
		var out    = createObject( "java", "java.lang.StringBuilder" ).init();

		out.append( "<html><head><title>" & encodeForHTML( titleOf( one ) ) & "</title><style>" & css() & "</style></head><body>" );
		out.append( heading( one, arguments.from ) );
		out.append( summary( totals, one.reserve ) );
		out.append( assetsTable( one.assets ) );
		out.append( entries( "Assets sold or collected", one.collected, totals.collected ) );
		out.append( entries( "Income received", one.income, totals.income ) );
		out.append( entries( "Expenses paid", one.expenses, totals.expenses ) );
		out.append( entries( "Debts paid", one.debtsPaid, totals.debtsPaid ) );
		out.append( debtsTable( one.debtsOwed, totals.debtsOwed ) );
		out.append( entries( "Money paid to beneficiaries", one.paid, totals.paid, one.paidOthers ?: "" ) );
		out.append( entries( "Assets handed to beneficiaries, at the value recorded", one.handedOver, totals.handedOver, one.handedOverOthers ?: "" ) );

		return out.append( "</body></html>" ).toString();
	}

	/** "Estate account - Ann Example", with whose copy it is. */
	string function titleOf( required struct account ){
		return "Estate account - " & arguments.account.deceasedName & ( len( arguments.account.preparedFor ) ? " - for " & arguments.account.preparedFor : "" );
	}

	/* ----------------------------------------------------------- internals */

	private string function heading( required struct account, required struct from ){
		var out = "<table cellspacing=""0"" class=""plain""><tr><td width=""58%"" valign=""top""><div class=""firm"">" & encodeForHTML( arguments.from.name ) & "</div>";

		if ( len( arguments.from.abn ) ) {
			out &= "<div>ABN " & encodeForHTML( spacedAbn( arguments.from.abn ) ) & "</div>";
		}

		out &= block( arguments.from.lines ) & "</td><td width=""42%"" valign=""top"" align=""right""><div class=""heading"">Estate account</div>";
		out &= "<div>As at " & dayText( arguments.account.asOf ) & "</div></td></tr></table>";
		out &= "<table cellspacing=""0"" class=""plain gap""><tr><td width=""58%"" valign=""top""><div class=""label"">Estate of</div><div><b>" & withBreaks( arguments.account.deceasedName ) & "</b></div>";
		out &= "<div>Died " & dayText( arguments.account.dateOfDeath ) & "</div></td><td width=""42%"" valign=""top"" align=""right"">";

		if ( len( arguments.account.preparedFor ) ) {
			out &= "<div class=""label"">Prepared for</div><div>" & withBreaks( arguments.account.preparedFor ) & "</div>";
		}

		return out & "</td></tr></table>";
	}

	private string function summary( required struct totals, required string reserve ){
		var sums = arguments.totals;
		var rows = [
			[ "Assets sold or collected", sums.collected, false ],
			[ "Income received", sums.income, false ],
			[ "Total received", sums.moneyIn, true ],
			[ "Expenses paid", sums.expenses, false ],
			[ "Debts paid", sums.debtsPaid, false ],
			[ "Money paid to beneficiaries", sums.paid, false ],
			[ "Total paid out", sums.moneyOut, true ],
			[ "In hand (received less paid out)", sums.inHand, true ],
			[ "Less debts and claims not yet paid", sums.debtsOwed, false ],
			[ "Less money held back", arguments.reserve, false ],
			[ "Money left after these", sums.left, true ]
		];
		var out  = sectionHead( "Summary" ) & "<table cellspacing=""0"" class=""lines"">";

		for ( var row in rows ) {
			out &= "<tr>" & cell( strong( encodeForHTML( row[ 1 ] ), row[ 3 ] ), "76%" ) & cell( strong( dollars( row[ 2 ] ), row[ 3 ] ), "24%", true ) & "</tr>";
		}

		return out & "</table><div class=""small"">Assets the estate still holds, and assets handed to beneficiaries, are not money and are listed separately below.</div>";
	}

	private string function assetsTable( required array assets ){
		var out = sectionHead( "Assets of the estate" );

		if ( arguments.assets.isEmpty() ) {
			return out & "<div>None recorded.</div>";
		}

		out &= "<table cellspacing=""0"" class=""lines""><tr><th width=""40%"" align=""left"">Asset</th><th width=""28%"" align=""right"">Latest value</th><th width=""32%"" align=""right"">Now</th></tr>";

		for ( var asset in arguments.assets ) {
			var value = len( asset.value ) ? dollars( asset.value ) & "<br/>" & dayText( asset.valuedOn ) : "Not valued";
			var now   = "Still held";

			if ( asset.status != "held" ) {
				now = ( asset.status == "realised" ? "Sold or collected" : "Handed to a beneficiary" ) & "<br/>" & dayText( asset.outcomeOn ) & ", " & dollars( asset.outcome );
			}

			out &= "<tr>" & cell( withBreaks( asset.description ), "40%" ) & cell( value, "28%", true ) & cell( now, "32%", true ) & "</tr>";
		}

		return out & "</table>";
	}

	private string function debtsTable( required array debts, required string total ){
		if ( arguments.debts.isEmpty() ) {
			return "";
		}

		var out = sectionHead( "Debts and claims not yet paid" ) & "<table cellspacing=""0"" class=""lines"">";

		for ( var debt in arguments.debts ) {
			out &= "<tr>" & cell( withBreaks( debt.creditorName ), "36%" ) & cell( withBreaks( debt.description ), "44%" ) & cell( dollars( debt.outstanding ), "20%", true ) & "</tr>";
		}

		return out & totalRow( 2, arguments.total ) & "</table>";
	}

	/**
	 * One kind of entry, dated, with its total. Left out when there are none.
	 *
	 * @others In one beneficiary's copy, what the others were given, together
	 */
	private string function entries( required string title, required array rows, required string total, string others = "" ){
		var hasOthers = len( arguments.others ) && !variables.money.isZero( arguments.others );

		if ( arguments.rows.isEmpty() && !hasOthers ) {
			return "";
		}

		var out = sectionHead( arguments.title ) & "<table cellspacing=""0"" class=""lines"">";

		for ( var row in arguments.rows ) {
			out &= "<tr>" & cell( replace( dateFormat( row.journalDate, "d mmm yyyy" ), " ", "&nbsp;", "all" ), "20%" ) & cell( withBreaks( row.counterpartyName ), "26%" )
				& cell( withBreaks( row.description ), "34%" ) & cell( dollars( row.amount ), "20%", true ) & "</tr>";
		}

		if ( hasOthers ) {
			out &= "<tr>" & cell( "&nbsp;", "20%" ) & cell( "Other beneficiaries", "26%" ) & cell( "In total", "34%" ) & cell( dollars( arguments.others ), "20%", true ) & "</tr>";
		}

		return out & totalRow( 3, arguments.total ) & "</table>";
	}

	private string function totalRow( required numeric span, required string total ){
		return "<tr><td colspan=""#arguments.span#""><b>Total</b></td><td align=""right""><b>" & dollars( arguments.total ) & "</b></td></tr>";
	}

	private string function sectionHead( required string title ){
		return "<div class=""section""><b>" & encodeForHTML( arguments.title ) & "</b></div>";
	}

	/** @content Already escaped */
	private string function cell( required string content, required string width, boolean toRight = false ){
		return "<td width=""#arguments.width#"" valign=""top"" align=""" & ( arguments.toRight ? "right" : "left" ) & """>" & ( len( arguments.content ) ? arguments.content : "&nbsp;" ) & "</td>";
	}

	private string function strong( required string content, required boolean isStrong ){
		return arguments.isStrong ? "<b>" & arguments.content & "</b>" : arguments.content;
	}

}
