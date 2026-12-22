/**
 * Reads the cells of an Excel workbook (.xlsx), and nothing else about it.
 *
 * Written on `java.util.zip` and the StAX parser ColdFusion already carries,
 * so it needs no ColdFusion package (`cfspreadsheet` does).
 *
 * The file comes from outside, so: no DTDs or external entities, and a limit
 * on unpacked bytes, rows and columns, each checked while reading rather than
 * after. The caller has already checked that it is an Office archive.
 *
 *     read( path ) -> {
 *         date1904 : boolean,
 *         sheets   : [ { name, rows : [ { row : 2, cells : { "1" : { text, isNumber, isError } } } ] } ]
 *     }
 *
 * A formula gives the value Excel last worked out. An empty cell is absent.
 */
component singleton {

	// Held in memory while it is read, on a server with 512 MB: 32 MB. The
	// fullest template (5,000 rows, every column) needs about a third of it.
	variables.MAX_PART_BYTES = 33554432;
	variables.MAX_ROW        = 20000;
	variables.MAX_COLUMN     = 200;
	variables.MAX_CELLS      = 600000;
	variables.MAX_SHEETS     = 20;

	// StAX event numbers.
	variables.START = 1;
	variables.END   = 2;
	variables.TEXT  = 4;
	variables.CDATA = 12;

	/** @throws DataImports.InvalidFile */
	struct function read( required string path ){
		var archive = "";

		try {
			archive = createObject( "java", "java.util.zip.ZipFile" ).init( arguments.path );

			var book   = readWorkbook( archive );
			var shared = readSharedStrings( archive );
			var result = { "date1904" : book.date1904, "sheets" : [] };

			for ( var sheet in book.sheets ) {
				result.sheets.append( { "name" : sheet.name, "rows" : readSheet( archive, sheet.part, shared ) } );
			}

			return result;
		} catch ( "DataImports.InvalidFile" e ) {
			rethrow;
		} catch ( any e ) {
			throw(
				type         = "DataImports.InvalidFile",
				message      = "That file could not be read. Open it in Excel, save it again as an Excel workbook (.xlsx), and upload that.",
				extendedInfo = "file",
				detail       = e.message
			);
		} finally {
			if ( !isSimpleValue( archive ) ) {
				archive.close();
			}
		}
	}

	/* ---------------------------------------------------------------- parts */

	private struct function readWorkbook( required any archive ){
		var targets = {};
		var reader  = open( arguments.archive, "xl/_rels/workbook.xml.rels" );

		while ( reader.hasNext() ) {
			if ( reader.next() == variables.START && reader.getLocalName() == "Relationship" ) {
				targets[ attribute( reader, "Id" ) ] = attribute( reader, "Target" );
			}
		}

		var book = { "date1904" : false, "sheets" : [] };

		reader = open( arguments.archive, "xl/workbook.xml" );

		while ( reader.hasNext() ) {
			if ( reader.next() != variables.START ) {
				continue;
			}

			var tag = reader.getLocalName();

			if ( tag == "workbookPr" ) {
				book.date1904 = listFindNoCase( "1,true", attribute( reader, "date1904" ) ) > 0;
			} else if ( tag == "sheet" ) {
				// Both the sheet's own number and its relationship are called `id`; the second is `r:id`.
				var target = targets[ relationshipId( reader ) ];

				if ( book.sheets.len() >= variables.MAX_SHEETS ) {
					refuse( "That workbook has too many sheets." );
				}

				book.sheets.append( {
					"name" : attribute( reader, "name" ),
					"part" : left( target, 1 ) == "/" ? mid( target, 2, len( target ) ) : "xl/" & target
				} );
			}
		}

		return book;
	}

	/** The shared text table: a java List, because a CFML array this long is copied on every call. */
	private any function readSharedStrings( required any archive ){
		var found = createObject( "java", "java.util.ArrayList" ).init();

		// A workbook with no text in it, or one that keeps text in the cells, has none.
		if ( !hasPart( arguments.archive, "xl/sharedStrings.xml" ) ) {
			return found;
		}

		var reader = open( arguments.archive, "xl/sharedStrings.xml" );

		while ( reader.hasNext() ) {
			if ( reader.next() == variables.START && reader.getLocalName() == "si" ) {
				found.add( richText( reader, "si" ) );
			}
		}

		return found;
	}

	private array function readSheet( required any archive, required string part, required any shared ){
		var rows    = [];
		var reader  = open( arguments.archive, arguments.part );
		var rowNo   = 0;
		var colNo   = 0;
		var seen    = 0;
		var current = {};

		while ( reader.hasNext() ) {
			var happened = reader.next();

			if ( happened == variables.END && reader.getLocalName() == "row" ) {
				if ( !structIsEmpty( current ) ) {
					rows.append( { "row" : rowNo, "cells" : current } );
				}
				continue;
			}

			if ( happened != variables.START ) {
				continue;
			}

			var tag = reader.getLocalName();

			if ( tag == "row" ) {
				var given = attribute( reader, "r" );

				// Numbers are optional: a row without one follows the last.
				rowNo   = len( given ) ? val( given ) : rowNo + 1;
				colNo   = 0;
				current = {};
			} else if ( tag == "c" ) {
				var at = attribute( reader, "r" );

				colNo = len( at ) ? columnNumber( at ) : colNo + 1;

				var cell = readCell( reader, arguments.shared );

				if ( !len( cell.text ) ) {
					continue;
				}

				seen++;

				if ( rowNo > variables.MAX_ROW || seen > variables.MAX_CELLS ) {
					refuse( "That workbook is too large. Split it into smaller files." );
				}

				// Far to the right is a stray cell, not a column of the template.
				if ( colNo <= variables.MAX_COLUMN ) {
					current[ toString( colNo ) ] = cell;
				}
			}
		}

		return rows;
	}

	/** Reads to the end of the `c` element the reader stands on. */
	private struct function readCell( required any reader, required any shared ){
		var kind  = attribute( arguments.reader, "t" );
		var value = "";

		while ( arguments.reader.hasNext() ) {
			var happened = arguments.reader.next();

			if ( happened == variables.END && arguments.reader.getLocalName() == "c" ) {
				break;
			}

			if ( happened == variables.START ) {
				var tag = arguments.reader.getLocalName();

				if ( tag == "v" ) {
					value = textUntil( arguments.reader, "v" );
				} else if ( tag == "is" ) {
					value = richText( arguments.reader, "is" );
				}
			}
		}

		if ( kind == "s" && len( value ) ) {
			value = arguments.shared.get( javacast( "int", value ) );
		} else if ( kind == "b" ) {
			value = value == "1" ? "Yes" : "No";
		}

		return {
			"text"     : trim( value ),
			"isNumber" : ( kind == "" || kind == "n" ) && isNumeric( value ),
			"isError"  : kind == "e"
		};
	}

	/* ------------------------------------------------------------ internals */

	/** The text of every `t` inside, leaving out the reading aids (`rPh`) some languages add. */
	private string function richText( required any reader, required string closing ){
		var out     = createObject( "java", "java.lang.StringBuilder" ).init();
		var reading = false;

		while ( arguments.reader.hasNext() ) {
			var happened = arguments.reader.next();

			if ( happened == variables.END ) {
				var ended = arguments.reader.getLocalName();

				if ( ended == arguments.closing ) {
					break;
				}
				if ( ended == "rPh" ) {
					reading = false;
				}
			} else if ( happened == variables.START ) {
				var tag = arguments.reader.getLocalName();

				if ( tag == "rPh" ) {
					reading = true;
				} else if ( tag == "t" ) {
					var piece = textUntil( arguments.reader, "t" );

					if ( !reading ) {
						out.append( javacast( "string", piece ) );
					}
				}
			}
		}

		return out.toString();
	}

	private string function textUntil( required any reader, required string closing ){
		var out = createObject( "java", "java.lang.StringBuilder" ).init();

		while ( arguments.reader.hasNext() ) {
			var happened = arguments.reader.next();

			if ( happened == variables.TEXT || happened == variables.CDATA ) {
				out.append( javacast( "string", arguments.reader.getText() ) );
			} else if ( happened == variables.END && arguments.reader.getLocalName() == arguments.closing ) {
				break;
			}
		}

		return out.toString();
	}

	private any function open( required any archive, required string name ){
		var entry = arguments.archive.getEntry( arguments.name );

		if ( isNull( entry ) ) {
			refuse( "That file is missing part of its workbook. Save it again from Excel as .xlsx." );
		}

		// Read whole with a limit, not trusted from the size the archive
		// states: a small file can unpack to gigabytes.
		var stream = arguments.archive.getInputStream( entry );

		try {
			var bytes = stream.readNBytes( javacast( "int", variables.MAX_PART_BYTES + 1 ) );
		} finally {
			stream.close();
		}

		if ( arrayLen( bytes ) > variables.MAX_PART_BYTES ) {
			refuse( "That workbook is too large. Split it into smaller files." );
		}

		var factory = createObject( "java", "javax.xml.stream.XMLInputFactory" ).newInstance();

		factory.setProperty( "javax.xml.stream.supportDTD", javacast( "boolean", false ) );
		factory.setProperty( "javax.xml.stream.isSupportingExternalEntities", javacast( "boolean", false ) );

		return factory.createXMLStreamReader( createObject( "java", "java.io.ByteArrayInputStream" ).init( bytes ) );
	}

	private boolean function hasPart( required any archive, required string name ){
		var entry = arguments.archive.getEntry( arguments.name );

		return !isNull( entry );
	}

	private string function attribute( required any reader, required string name ){
		for ( var i = 0; i < arguments.reader.getAttributeCount(); i++ ) {
			if ( compare( arguments.reader.getAttributeLocalName( javacast( "int", i ) ), arguments.name ) == 0 ) {
				return arguments.reader.getAttributeValue( javacast( "int", i ) );
			}
		}

		return "";
	}

	private string function relationshipId( required any reader ){
		for ( var i = 0; i < arguments.reader.getAttributeCount(); i++ ) {
			var space = arguments.reader.getAttributeNamespace( javacast( "int", i ) );

			if ( !isNull( space ) && len( space ) && arguments.reader.getAttributeLocalName( javacast( "int", i ) ) == "id" ) {
				return arguments.reader.getAttributeValue( javacast( "int", i ) );
			}
		}

		return "";
	}

	/** "C14" -> 3 */
	private numeric function columnNumber( required string cellName ){
		var letters = uCase( reReplace( arguments.cellName, "[^A-Za-z]", "", "all" ) );
		var total   = 0;

		for ( var i = 1; i <= len( letters ); i++ ) {
			total = total * 26 + asc( mid( letters, i, 1 ) ) - 64;
		}

		return total;
	}

	private function refuse( required string message ){
		throw( type = "DataImports.InvalidFile", message = arguments.message, extendedInfo = "file" );
	}

}
