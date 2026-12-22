/**
 * An invoice laid out for printing, as HTML for `PdfWriter@documents`.
 *
 * It prints what the invoice holds and what the firm wrote in its invoice
 * details, and adds no wording of its own about the law: see
 * InvoiceSettingsService. Every value is escaped, so a description can never
 * add markup.
 */
component singleton extends="billing.models.PrintedPage" {

	/**
	 * @invoice As `InvoiceService.get()` gives it.
	 * @details The firm's invoice settings.
	 * @from    { name, lines } the firm's name and its address, phone and email lines
	 * @to      { name, lines } who is billed and their address lines
	 * @asOf    The day this is made (yyyy-mm-dd): what is paid is true on it
	 */
	string function html(
		required struct invoice,
		required struct details,
		required struct from,
		required struct to,
		required string asOf
	){
		var bill    = arguments.invoice;
		var isDraft = bill.status == "draft";
		var out     = createObject( "java", "java.lang.StringBuilder" ).init();

		out.append( "<html><head><title>" & encodeForHTML( titleOf( bill ) ) & "</title><style>" & css() & "</style></head><body>" );

		out.append( "<table cellspacing=""0"" class=""plain""><tr><td width=""58%"" valign=""top""><div class=""firm"">" & encodeForHTML( arguments.from.name ) & "</div>" );

		if ( len( arguments.details.abn ) ) {
			out.append( "<div>ABN " & encodeForHTML( spacedAbn( arguments.details.abn ) ) & "</div>" );
		}

		out.append( block( arguments.from.lines ) & "</td><td width=""42%"" valign=""top"" align=""right"">" );
		out.append( "<div class=""heading"">" & encodeForHTML( headingOf( bill, arguments.details ) ) & "</div>" );

		if ( isDraft ) {
			out.append( "<div><b>Not issued. Nothing is payable on this draft.</b></div>" );
		} else {
			out.append( "<div>Number: <b>" & encodeForHTML( bill.invoiceNumber ) & "</b></div>" );
			out.append( "<div>Issued: " & dayText( bill.issuedOn ) & "</div>" );
		}

		if ( len( bill.dueOn ) ) {
			out.append( "<div>Due: " & dayText( bill.dueOn ) & "</div>" );
		}

		out.append( "</td></tr></table>" );

		out.append( "<table cellspacing=""0"" class=""plain gap""><tr><td width=""58%"" valign=""top""><div class=""label"">To</div><div><b>" & encodeForHTML( arguments.to.name ) & "</b></div>" );
		out.append( block( arguments.to.lines ) & "</td><td width=""42%"" valign=""top"" align=""right""><div class=""label"">Matter</div>" );
		out.append( "<div>" & encodeForHTML( bill.matterNumber ) & "</div><div>" & encodeForHTML( bill.matterTitle ) & "</div></td></tr></table>" );

		out.append( linesTable( bill ) );
		out.append( totalsTable( bill, arguments.asOf ) );

		if ( !isDraft && len( arguments.details.paymentDetails ) ) {
			out.append( "<div class=""section""><div class=""label"">How to pay</div>" & paragraphs( arguments.details.paymentDetails ) & "</div>" );
		}

		if ( len( arguments.details.closingText ) ) {
			out.append( "<div class=""section small"">" & paragraphs( arguments.details.closingText ) & "</div>" );
		}

		out.append( "</body></html>" );

		return out.toString();
	}

	/** "Invoice INV000001", or "Draft invoice". */
	string function titleOf( required struct invoice ){
		return arguments.invoice.status == "draft" ? "Draft invoice" : "Invoice #arguments.invoice.invoiceNumber#";
	}

	/* ----------------------------------------------------------- internals */

	private string function headingOf( required struct invoice, required struct details ){
		if ( arguments.invoice.status == "draft" ) {
			return "Draft invoice";
		}

		return len( arguments.details.heading ) ? arguments.details.heading : "Invoice";
	}

	private string function linesTable( required struct invoice ){
		var out = createObject( "java", "java.lang.StringBuilder" ).init();

		out.append( "<table cellspacing=""0"" class=""lines gap""><tr><th width=""16%"" align=""left"">Date</th><th width=""40%"" align=""left"">Description</th>" );
		out.append( "<th width=""10%"" align=""right"">Time</th><th width=""15%"" align=""right"">Before GST</th><th width=""13%"" align=""right"">GST</th></tr>" );

		for ( var line in arguments.invoice.lines ) {
			out.append( "<tr><td valign=""top"">" & ( len( line.workDate ) ? replace( dateFormat( line.workDate, "d mmm yyyy" ), " ", "&nbsp;", "all" ) : "&nbsp;" ) & "</td>" );
			out.append( "<td valign=""top"">" & withBreaks( line.description ) & "</td>" );
			out.append( "<td valign=""top"" align=""right"">" & ( len( line.minutes ) ? minutesText( line.minutes ) : "&nbsp;" ) & "</td>" );
			out.append( "<td valign=""top"" align=""right"">" & dollars( line.amountExGst ) & "</td>" );
			out.append( "<td valign=""top"" align=""right"">" & dollars( line.gstAmount ) & "</td></tr>" );
		}

		return out.append( "</table>" ).toString();
	}

	private string function totalsTable( required struct invoice, required string asOf ){
		var bill = arguments.invoice;
		var rows = [
			{ label : "Total before GST", amount : bill.subtotalExGst, strong : false },
			{ label : "GST", amount : bill.gstTotal, strong : false },
			{ label : "Total including GST", amount : bill.total, strong : true }
		];
		var hasPaid     = !variables.money.isZero( bill.paid );
		var hasCredited = !variables.money.isZero( bill.credited );

		if ( hasPaid ) {
			rows.append( { label : "Paid", amount : variables.money.subtract( 0, bill.paid ), strong : false } );
		}

		if ( hasCredited ) {
			rows.append( { label : "Credited", amount : variables.money.subtract( 0, bill.credited ), strong : false } );
		}

		if ( hasPaid || hasCredited ) {
			rows.append( { label : "Owing on #dayText( arguments.asOf )#", amount : bill.outstanding, strong : true } );
		}

		var out = "<table cellspacing=""0"" class=""plain gap"">";

		for ( var row in rows ) {
			var open  = row.strong ? "<b>" : "";
			var close = row.strong ? "</b>" : "";

			out &= "<tr><td width=""40%"">&nbsp;</td><td width=""38%"" align=""right"">#open##row.label##close#</td>"
				& "<td width=""20%"" align=""right"">#open##dollars( row.amount )##close#</td></tr>";
		}

		return out & "</table>";
	}

	private string function minutesText( required numeric minutes ){
		var hours = int( arguments.minutes / 60 );
		var rest  = arguments.minutes % 60;

		if ( hours == 0 ) {
			return rest & "m";
		}

		return rest == 0 ? hours & "h" : hours & "h&nbsp;" & rest & "m";
	}

}
