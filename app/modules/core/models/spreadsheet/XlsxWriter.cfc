/**
 * Writes a small Excel workbook (.xlsx): the import template, and reports.
 *
 * Built with `java.util.zip`, as DocxWriter is, so it needs no ColdFusion
 * package. All text is written into the cells, never as a formula. In Core
 * because modules that must not depend on each other write workbooks.
 */
component singleton {

	variables.HEAD = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
	variables.MAIN = "http://schemas.openxmlformats.org/spreadsheetml/2006/main";
	variables.REL  = "http://schemas.openxmlformats.org/officeDocument/2006/relationships";
	variables.PKG  = "http://schemas.openxmlformats.org/package/2006";
	variables.MIME = "application/vnd.openxmlformats-officedocument.spreadsheetml";

	// Position in the stylesheet's cellXfs below.
	variables.STYLE_LIST = [ "normal", "heading", "text", "date", "wrapped", "title", "amount", "whole", "bold", "boldAmount", "boldWhole", "headingRight" ];

	/**
	 * @sheets [ {
	 *     name, frozen : boolean (keep the first row in view), or
	 *     frozenRows  : how many rows to keep in view,
	 *     columns     : [ { width, style } ],
	 *     rows        : [ [ { text, style }, { number, style }, { date : "yyyy-mm-dd" or "", style } ] ],
	 *     validations : [ { column : 3, source : "Lists!$A$1:$A$9", lastRow : 5001 } ]
	 * } ]
	 */
	binary function write( required array sheets ){
		var types    = "";
		var list     = "";
		var links    = "";
		var buffer   = createObject( "java", "java.io.ByteArrayOutputStream" ).init();
		var zip      = createObject( "java", "java.util.zip.ZipOutputStream" ).init( buffer );
		var styleId  = arguments.sheets.len() + 1;

		try {
			for ( var n = 1; n <= arguments.sheets.len(); n++ ) {
				addEntry( zip, "xl/worksheets/sheet#n#.xml", sheetXml( arguments.sheets[ n ] ) );
				types &= '<Override PartName="/xl/worksheets/sheet#n#.xml" ContentType="#variables.MIME#.worksheet+xml"/>';
				list  &= '<sheet name="#escapeXml( arguments.sheets[ n ].name )#" sheetId="#n#" r:id="rId#n#"/>';
				links &= '<Relationship Id="rId#n#" Type="#variables.REL#/worksheet" Target="worksheets/sheet#n#.xml"/>';
			}

			addEntry( zip, "xl/workbook.xml", variables.HEAD & '<workbook xmlns="#variables.MAIN#" xmlns:r="#variables.REL#"><sheets>#list#</sheets></workbook>' );
			addEntry(
				zip,
				"xl/_rels/workbook.xml.rels",
				variables.HEAD & '<Relationships xmlns="#variables.PKG#/relationships">#links#<Relationship Id="rId#styleId#" Type="#variables.REL#/styles" Target="styles.xml"/></Relationships>'
			);
			addEntry( zip, "xl/styles.xml", stylesXml() );
			addEntry(
				zip,
				"_rels/.rels",
				variables.HEAD & '<Relationships xmlns="#variables.PKG#/relationships"><Relationship Id="rId1" Type="#variables.REL#/officeDocument" Target="xl/workbook.xml"/></Relationships>'
			);
			addEntry(
				zip,
				"[Content_Types].xml",
				variables.HEAD & '<Types xmlns="#variables.PKG#/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
					& '<Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="#variables.MIME#.sheet.main+xml"/>'
					& '<Override PartName="/xl/styles.xml" ContentType="#variables.MIME#.styles+xml"/>#types#</Types>'
			);
		} finally {
			zip.close();
		}

		return buffer.toByteArray();
	}

	private string function sheetXml( required struct sheet ){
		var out = createObject( "java", "java.lang.StringBuilder" ).init();

		out.append( variables.HEAD & '<worksheet xmlns="#variables.MAIN#"><sheetViews><sheetView workbookViewId="0">' );

		var frozenRows = structKeyExists( arguments.sheet, "frozenRows" ) ? arguments.sheet.frozenRows : ( arguments.sheet.frozen ? 1 : 0 );

		if ( frozenRows > 0 ) {
			out.append( '<pane ySplit="#frozenRows#" topLeftCell="A#frozenRows + 1#" activePane="bottomLeft" state="frozen"/>' );
		}

		out.append( "</sheetView></sheetViews><cols>" );

		for ( var c = 1; c <= arguments.sheet.columns.len(); c++ ) {
			var column = arguments.sheet.columns[ c ];

			out.append( '<col min="#c#" max="#c#" width="#column.width#" style="#styleNumber( column.style )#" customWidth="1"/>' );
		}

		out.append( "</cols><sheetData>" );

		for ( var r = 1; r <= arguments.sheet.rows.len(); r++ ) {
			out.append( '<row r="#r#">' );

			var cells = arguments.sheet.rows[ r ];

			for ( var i = 1; i <= cells.len(); i++ ) {
				out.append( cellXml( cells[ i ], columnLetters( i ) & r ) );
			}

			out.append( "</row>" );
		}

		out.append( "</sheetData>" );

		if ( arguments.sheet.validations.len() ) {
			out.append( '<dataValidations count="#arguments.sheet.validations.len()#">' );

			for ( var rule in arguments.sheet.validations ) {
				var letters = columnLetters( rule.column );

				// A warning, not a stop: the import explains a wrong value better than Excel does.
				out.append(
					'<dataValidation type="list" errorStyle="warning" allowBlank="1" showErrorMessage="1" sqref="#letters#2:#letters##rule.lastRow#"><formula1>'
						& escapeXml( rule.source ) & "</formula1></dataValidation>"
				);
			}

			out.append( "</dataValidations>" );
		}

		out.append( "</worksheet>" );

		return out.toString();
	}

	private string function cellXml( required struct cell, required string place ){
		var start  = '<c r="#arguments.place#" s="#styleNumber( arguments.cell.style )#"';
		var number = "";

		if ( structKeyExists( arguments.cell, "number" ) ) {
			number = toString( arguments.cell.number );
		} else if ( structKeyExists( arguments.cell, "date" ) ) {
			// Excel counts days from 30 December 1899.
			number = len( arguments.cell.date )
				? toString( javacast( "int", dateDiff( "d", createDate( 1899, 12, 30 ), parseDateTime( arguments.cell.date ) ) ) )
				: "";
		} else {
			return len( arguments.cell.text )
				? start & ' t="inlineStr"><is><t xml:space="preserve">' & escapeXml( arguments.cell.text ) & "</t></is></c>"
				: "";
		}

		if ( len( number ) && !reFind( "^-?[0-9]+(\.[0-9]+)?$", number ) ) {
			throw( type = "Spreadsheet.InvalidNumber", message = "[#number#] cannot be written as a number." );
		}

		return len( number ) ? start & "><v>" & number & "</v></c>" : "";
	}

	private string function stylesXml(){
		return variables.HEAD & '<styleSheet xmlns="#variables.MAIN#">'
			& '<numFmts count="1"><numFmt numFmtId="164" formatCode="dd/mm/yyyy"/></numFmts>'
			& '<fonts count="3"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="16"/><name val="Calibri"/></font></fonts>'
			& '<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
			& '<fill><patternFill patternType="solid"><fgColor rgb="FFDCE6F1"/><bgColor indexed="64"/></patternFill></fill></fills>'
			& '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
			& '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
			& '<cellXfs count="12">'
			& '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
			& '<xf numFmtId="49" fontId="1" fillId="2" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1"/>'
			& '<xf numFmtId="49" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
			& '<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
			& '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0" applyAlignment="1"><alignment vertical="top" wrapText="1"/></xf>'
			& '<xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
			& '<xf numFmtId="4" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1"/>'
			& '<xf numFmtId="3" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1"/>'
			& '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1"/>'
			& '<xf numFmtId="4" fontId="1" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1"/>'
			& '<xf numFmtId="3" fontId="1" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1"/>'
			& '<xf numFmtId="49" fontId="1" fillId="2" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyAlignment="1"><alignment horizontal="right"/></xf>'
			& "</cellXfs>"
			& '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>';
	}

	private numeric function styleNumber( required string style ){
		return variables.STYLE_LIST.find( arguments.style ) - 1;
	}

	/** 28 -> "AB" */
	string function columnLetters( required numeric position ){
		var letters = "";
		var rest    = arguments.position;

		while ( rest > 0 ) {
			var digit = ( rest - 1 ) mod 26;

			letters = chr( 65 + digit ) & letters;
			rest    = int( ( rest - 1 ) / 26 );
		}

		return letters;
	}

	private function addEntry( required any zip, required string name, required string content ){
		arguments.zip.putNextEntry( createObject( "java", "java.util.zip.ZipEntry" ).init( arguments.name ) );
		arguments.zip.write( charsetDecode( arguments.content, "utf-8" ) );
		arguments.zip.closeEntry();
	}

	/** XML text: escaped, and without the control characters XML cannot hold. */
	private string function escapeXml( required string text ){
		var clean = reReplace( arguments.text, "[\x00-\x08\x0B\x0C\x0E-\x1F]", "", "all" );

		clean = replace( clean, "&", "&amp;", "all" );
		clean = replace( clean, "<", "&lt;", "all" );
		clean = replace( clean, ">", "&gt;", "all" );

		return replace( clean, """", "&quot;", "all" );
	}

}
