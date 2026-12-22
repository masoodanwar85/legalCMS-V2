/**
 * Writes paragraphs, or a page of HTML, as a PDF, through ColdFusion's own renderer
 * (`cfdocument`), so no other library is installed. The text is escaped
 * before it becomes HTML: a merged value can never add markup.
 *
 * Needs the ColdFusion `document` package (`box server run-script`, or
 * `cfpm install document`); without it generation fails (a logged 500
 * naming the package) rather than producing only half the files.
 *
 * Unlike the .docx, a PDF carries its own creation date, so a regeneration's
 * PDF is not byte for byte the same; reproduction is proved on the .docx.
 */
component singleton {

	/** @paragraphs [ { style : normal|heading1|heading2, text } ] */
	binary function write( required array paragraphs, required string title ){
		var html = createObject( "java", "java.lang.StringBuilder" ).init();

		html.append( "<html><head><title>" & encodeForHTML( arguments.title ) & "</title><style>" );
		html.append( "body{font-family:Helvetica,Arial,sans-serif;font-size:11pt;line-height:1.4;color:##111}" );
		html.append( "p{margin:0 0 6pt 0;white-space:pre-wrap}h1{font-size:16pt;margin:12pt 0 6pt 0}h2{font-size:13pt;margin:10pt 0 4pt 0}" );
		html.append( "</style></head><body>" );

		for ( var paragraph in arguments.paragraphs ) {
			var text = len( paragraph.text ) ? encodeForHTML( paragraph.text ) : "&nbsp;";

			if ( paragraph.style == "heading1" ) {
				html.append( "<h1>" & text & "</h1>" );
			} else if ( paragraph.style == "heading2" ) {
				html.append( "<h2>" & text & "</h2>" );
			} else {
				html.append( "<p>" & text & "</p>" );
			}
		}

		html.append( "</body></html>" );

		return render( html.toString() );
	}

	/**
	 * A whole HTML page as an A4 PDF. Every value in it must already be escaped.
	 *
	 * No page numbers: `cfdocumentitem` was seen to hang the request on the
	 * second page of any PDF (ColdFusion 2025 update 15).
	 */
	binary function render( required string html ){
		var rendered = "";

		try {
			cfdocument(
				format       = "pdf",
				name         = "rendered",
				pagetype     = "A4",
				unit         = "cm",
				margintop    = "2.5",
				marginbottom = "2.5",
				marginleft   = "2.5",
				marginright  = "2.5",
				localUrl     = true
			) {
				writeOutput( html );
			}
		} catch ( any e ) {
			throw(
				// Not mapped to a 4xx: a missing package is the server's fault,
				// so it is logged as a 500 and the message is kept for the log.
				type    = "Documents.RendererMissing",
				message = "PDFs cannot be made on this server yet: install ColdFusion's document package (cfpm install document).",
				detail  = e.message
			);
		}

		return rendered;
	}

}
