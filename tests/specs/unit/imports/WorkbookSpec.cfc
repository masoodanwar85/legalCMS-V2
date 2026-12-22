/**
 * Reading a filled import template: Excel's own ways of storing text, numbers
 * and dates, and files that are damaged or made to do harm.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	function beforeAll(){
		super.beforeAll();
		variables.reader   = getInstance( "XlsxReader@imports" );
		variables.writer   = getInstance( "XlsxWriter@imports" );
		variables.template = getInstance( "ImportTemplate@imports" );
		variables.work     = getTempDirectory() & "zzt-workbooks-" & createUUID() & "/";
		directoryCreate( work );
	}

	function afterAll(){
		if ( directoryExists( work ) ) {
			directoryDelete( work, true );
		}
		super.afterAll();
	}

	function run(){
		describe( "The import template", function(){

			it( "reads back what it writes, markup and all", function(){
				var path = work & createUUID() & ".xlsx";
				var said = "Smith & <Sons> ""Pty"" " & chr( 233 ) & chr( 10 ) & "line two";

				fileWrite( path, writer.write( [ { "name" : "A & B", "frozen" : true, "columns" : [ { width : 20, style : "text" } ], "rows" : [ [ { text : said, style : "text" }, { text : "", style : "text" }, { text : "0412", style : "text" } ] ], "validations" : [] } ] ) );

				var sheet = reader.read( path ).sheets[ 1 ];

				expect( sheet.name ).toBe( "A & B" );
				expect( sheet.rows[ 1 ].cells[ "1" ].text ).toBeWithCase( said );
				expect( sheet.rows[ 1 ].cells ).notToHaveKey( "2" );
				expect( sheet.rows[ 1 ].cells[ "3" ].text ).toBe( "0412" );
				expect( sheet.rows[ 1 ].cells[ "3" ].isNumber ).toBeFalse();
			} );

			it( "puts back the leading zeros Excel drops, and reads its dates", function(){
				var read = people(
					[ "Type", "Mobile", "ABN", "Postcode", "Date of birth", "Client since", "Client number" ],
					[ text( "Person" ), number( "412000111" ), number( "5.1824753556E10" ), number( "800" ), number( "21946" ), text( "3/2/2021" ), number( "100.0" ) ]
				);
				var values = read.people[ 1 ].values;

				expect( values.mobile ).toBeWithCase( "0412000111" );
				expect( values.abn ).toBeWithCase( "51824753556" );
				expect( values.postcode ).toBeWithCase( "0800" );
				expect( values.dateOfBirth ).toBeWithCase( "1960-01-31" );
				expect( values.clientSince ).toBeWithCase( "2021-02-03" );
				expect( values.clientNumber ).toBeWithCase( "100" );
				expect( read.people[ 1 ].row ).toBe( 2 );
			} );

			it( "keeps a typed date as typed: Excel set to US dates would swap the day and month", function(){
				var path = work & createUUID() & ".xlsx";

				fileWrite( path, template.blank( [ "Probate" ], [ "Olivia Owner" ] ) );

				var zip    = createObject( "java", "java.util.zip.ZipFile" ).init( path );
				var people = charsetEncode( zip.getInputStream( zip.getEntry( "xl/worksheets/sheet2.xml" ) ).readAllBytes(), "utf-8" );

				zip.close();

				// Style 2 is text (numFmtId 49), the seventh column the date of birth.
				expect( reFind( '<col min="7" max="7" width="14" style="2"', people ) ).toBeGT( 0 );
			} );

			it( "refuses to guess at a date", function(){
				for ( var bad in [ text( "31/02/2020" ), text( "1/2/20" ), text( "Feb 2020" ), number( "12" ), text( "2020-13-01" ) ] ) {
					var row = people( [ "Type", "Date of birth" ], [ text( "Person" ), bad ] ).people[ 1 ];

					expect( row.problems.len() ).toBe( 1 );
					expect( row.problems[ 1 ].message ).toInclude( "is not a date" );
				}
			} );

			it( "says when a cell holds an Excel error, and when a column is not read", function(){
				var read = people( [ "Type", "Email", "Shoe size" ], [ text( "Person" ), '<c r="@" t="e"><v>##REF!</v></c>', number( "9" ) ] );

				expect( read.people[ 1 ].problems[ 1 ].message ).toInclude( "Excel error" );
				expect( read.notes[ 1 ] ).toInclude( "Shoe size" );
			} );

			it( "finds headings whatever their case, order or spacing, and refuses one that is there twice", function(){
				expect( people( [ "family NAME", "type " ], [ text( "Citizen" ), text( "Person" ) ] ).people[ 1 ].values.familyName ).toBe( "Citizen" );
				expect( () => people( [ "Type", "Email", "email" ], [ text( "Person" ) ] ) ).toThrow( "DataImports.InvalidFile" );
			} );

		} );

		describe( "A workbook that is not what it says", function(){

			it( "is refused when it is not a zip, or a zip with no workbook", function(){
				var path = work & "plain.xlsx";
				fileWrite( path, "hello" );

				expect( () => reader.read( path ) ).toThrow( "DataImports.InvalidFile" );

				var other = zipped( { "readme.txt" : "hello" } );
				expect( () => reader.read( other ) ).toThrow( "DataImports.InvalidFile" );
			} );

			it( "never expands an outside entity", function(){
				fileWrite( work & "secret.txt", "TOPSECRET" );

				var evil = '<?xml version="1.0"?><!DOCTYPE worksheet [ <!ENTITY x SYSTEM "file://#work#secret.txt"> ]>'
					& '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData><row r="1"><c r="A1" t="inlineStr"><is><t>&x;</t></is></c></row></sheetData></worksheet>';
				var path = workbook( evil );
				var got  = "";

				try {
					got = serializeJSON( reader.read( path ) );
				} catch ( DataImports.InvalidFile e ) {
					got = e.message & e.detail;
				}

				expect( got ).notToInclude( "TOPSECRET" );
			} );

			it( "is refused when it unpacks to far more than its size", function(){
				var path = workbook( sheetOf( [ '<c r="A1" t="inlineStr"><is><t>@@</t></is></c>' ] ), 40 );

				expect( getFileInfo( path ).size ).toBeLT( 1024 * 1024 );
				expect( () => reader.read( path ) ).toThrow( "DataImports.InvalidFile" );
			} );

		} );
	}

	/* ------------------------------------------------------------ internals */

	private string function text( required string said ){
		return '<c r="@" t="inlineStr"><is><t>#encodeForXML( arguments.said )#</t></is></c>';
	}

	private string function number( required string said ){
		return '<c r="@"><v>#arguments.said#</v></c>';
	}

	/** The template reader's answer for one row of cells under these headings. */
	private struct function people( required array headings, required array cells ){
		return template.readFile( workbook( sheetOf( arguments.headings.map( ( h ) => text( h ) ), arguments.cells ) ) );
	}

	private string function sheetOf( required array first, array second = [] ){
		var xml = '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>';

		for ( var r = 1; r <= 2; r++ ) {
			var cells = r == 1 ? arguments.first : arguments.second;

			xml &= '<row r="#r#">';
			for ( var c = 1; c <= cells.len(); c++ ) {
				xml &= replace( cells[ c ], 'r="@"', 'r="#chr( 64 + c )##r#"' );
			}
			xml &= "</row>";
		}

		return xml & "</sheetData></worksheet>";
	}

	/** @paddingMb put this much text where the sheet says @@ */
	private string function workbook( required string sheetXml, numeric paddingMb = 0 ){
		return zipped( {
			"xl/workbook.xml"            : '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="People and organisations" sheetId="1" r:id="rId1"/></sheets></workbook>',
			"xl/_rels/workbook.xml.rels" : '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/></Relationships>',
			"xl/worksheets/sheet1.xml"   : arguments.sheetXml
		}, arguments.paddingMb );
	}

	private string function zipped( required struct parts, numeric paddingMb = 0 ){
		var path = work & createUUID() & ".xlsx";
		var out  = createObject( "java", "java.util.zip.ZipOutputStream" ).init( createObject( "java", "java.io.FileOutputStream" ).init( path ) );

		for ( var name in arguments.parts ) {
			out.putNextEntry( createObject( "java", "java.util.zip.ZipEntry" ).init( name ) );

			var cut = find( "@@", arguments.parts[ name ] );

			// Written a piece at a time: a string this size would take the memory the reader is meant to save.
			if ( arguments.paddingMb > 0 && cut > 0 ) {
				var piece = charsetDecode( repeatString( "a", 1024 * 1024 ), "utf-8" );

				out.write( charsetDecode( left( arguments.parts[ name ], cut - 1 ), "utf-8" ) );
				for ( var n = 1; n <= arguments.paddingMb; n++ ) {
					out.write( piece );
				}
				out.write( charsetDecode( mid( arguments.parts[ name ], cut + 2, len( arguments.parts[ name ] ) ), "utf-8" ) );
			} else {
				out.write( charsetDecode( arguments.parts[ name ], "utf-8" ) );
			}
			out.closeEntry();
		}
		out.close();

		return path;
	}

}
