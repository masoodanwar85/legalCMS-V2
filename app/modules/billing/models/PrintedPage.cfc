/**
 * What every page laid out for printing shares: its look, and values written
 * for a reader. Extended by InvoicePage and, in the estates module, by
 * EstateAccountPage.
 *
 * Tables and plain CSS only: ColdFusion's PDF renderer knows little newer.
 */
component {

	property name="money" inject="Money@billing";

	/** "2020-06-01" as "1 June 2020"; "" stays "". */
	string function dayText( required string day ){
		return len( arguments.day ) ? dateFormat( createDate( left( arguments.day, 4 ), mid( arguments.day, 6, 2 ), right( arguments.day, 2 ) ), "d mmmm yyyy" ) : "";
	}

	/** "1234.50" as "$1,234.50", from the text: no amount passes through a double. */
	string function dollars( required string amount ){
		var exact   = variables.money.add( arguments.amount, 0 );
		var isMinus = left( exact, 1 ) == "-";
		var whole   = listFirst( isMinus ? mid( exact, 2, len( exact ) ) : exact, "." );
		var grouped = reReplace( whole, "(\d)(?=(\d{3})+$)", "\1,", "all" );

		return ( isMinus ? "-" : "" ) & "$" & grouped & "." & listLast( exact, "." );
	}

	/* ----------------------------------------------------------- internals */

	private string function spacedAbn( required string abn ){
		return len( arguments.abn ) == 11
			? left( arguments.abn, 2 ) & " " & mid( arguments.abn, 3, 3 ) & " " & mid( arguments.abn, 6, 3 ) & " " & right( arguments.abn, 3 )
			: arguments.abn;
	}

	private string function block( required array lines ){
		var out = "";

		for ( var line in arguments.lines ) {
			out &= "<div>" & encodeForHTML( line ) & "</div>";
		}

		return out;
	}

	private string function paragraphs( required string text ){
		return "<div>" & withBreaks( arguments.text ) & "</div>";
	}

	/**
	 * Escaped line by line: `encodeForHTML` turns a line feed into an entity the
	 * renderer ignores. A run of over 30 characters (a web address) gets a
	 * space every 30: the renderer shrinks the whole page to fit a word that
	 * cannot wrap, and ignores every other way of letting it.
	 */
	private string function withBreaks( required string text ){
		var out = [];

		for ( var line in listToArray( replace( arguments.text, chr( 13 ), "", "all" ), chr( 10 ), true ) ) {
			out.append( encodeForHTML( reReplace( line, "(\S{30})(?=\S)", "\1 ", "all" ) ) );
		}

		return out.toList( "<br/>" );
	}

	/** The body has no margin: PdfWriter sets the page's, and a second one can push out an empty last page. */
	private string function css(){
		return "body{margin:0;padding:0;font-family:Helvetica,Arial,sans-serif;font-size:10pt;line-height:1.35;color:##111}"
			& "table{width:100%;border-collapse:collapse;table-layout:fixed}"
			& ".gap{margin-top:18pt}"
			& ".firm{font-size:14pt;font-weight:bold}"
			& ".heading{font-size:18pt;font-weight:bold}"
			& ".label{font-size:9pt;color:##555}"
			& ".lines th{border-bottom:1pt solid ##333;font-size:9pt;padding:4pt 2pt}"
			& ".lines td{border-bottom:0.5pt solid ##bbb;font-size:9pt;padding:4pt 2pt}"
			& ".plain td{padding:2pt 3pt}"
			& ".section{margin-top:18pt}"
			& ".small{font-size:9pt}";
	}

}
