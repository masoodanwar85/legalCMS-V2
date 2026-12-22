/**
 * The spreadsheet a firm fills in: its columns, the blank workbook, and
 * turning a filled one back into rows of named text values.
 *
 * One list of columns drives all three, so the template and the reader
 * cannot disagree. Values are only tidied here (dates to yyyy-mm-dd, the
 * leading zeros Excel drops). Whether they make sense is ImportPlanner's job.
 */
component singleton {

	property name="workbooks" inject="XlsxReader@imports";
	property name="writer"    inject="XlsxWriter@imports";

	this.MAX_ROWS = 5000;

	variables.PEOPLE_SHEET = "People and organisations";
	variables.MATTER_SHEET = "Open matters";

	/**
	 * `type`: text, date, or `digits` with the length Excel's lost leading
	 * zeros are put back to. `from` names a list on the Lists sheet.
	 */
	variables.PEOPLE_COLUMNS = [
		{ key : "kind",             label : "Type",              type : "text", width : 14, from : "kinds", hint : "Person or Organisation. Required." },
		{ key : "title",            label : "Title",             type : "text", width : 8,  hint : "Mr, Ms, Dr" },
		{ key : "givenNames",       label : "Given name",        type : "text", width : 18, hint : "People only." },
		{ key : "middleNames",      label : "Middle names",      type : "text", width : 18, hint : "People only." },
		{ key : "familyName",       label : "Family name",       type : "text", width : 20, hint : "People only. A person needs a given name or a family name." },
		{ key : "preferredName",    label : "Preferred name",    type : "text", width : 16, hint : "What they are called, if not their given name." },
		{ key : "dateOfBirth",      label : "Date of birth",     type : "date", width : 14, hint : "Day/month/year, such as 31/01/1960." },
		{ key : "dateOfDeath",      label : "Date of death",     type : "date", width : 14, hint : "" },
		{ key : "occupation",       label : "Occupation",        type : "text", width : 18, hint : "" },
		{ key : "legalName",        label : "Organisation name", type : "text", width : 30, hint : "Organisations only. Required for them." },
		{ key : "tradingName",      label : "Trading name",      type : "text", width : 24, hint : "Organisations only." },
		{ key : "organisationType", label : "Organisation type", type : "text", width : 18, from : "organisationTypes", hint : "Blank means a company." },
		{ key : "abn",              label : "ABN",               type : "digits", digits : 11, width : 16, hint : "11 digits, checked." },
		{ key : "acn",              label : "ACN",               type : "digits", digits : 9,  width : 14, hint : "9 digits, checked." },
		{ key : "email",            label : "Email",             type : "text", width : 28, hint : "" },
		{ key : "mobile",           label : "Mobile",            type : "phone", width : 16, hint : "" },
		{ key : "phone",            label : "Other phone",       type : "phone", width : 16, hint : "" },
		{ key : "line1",            label : "Address",           type : "text", width : 28, hint : "Street or PO box." },
		{ key : "line2",            label : "Address line 2",    type : "text", width : 20, hint : "" },
		{ key : "suburb",           label : "Suburb",            type : "text", width : 18, hint : "" },
		{ key : "state",            label : "State",             type : "text", width : 8,  hint : "" },
		{ key : "postcode",         label : "Postcode",          type : "digits", digits : 4, width : 10, hint : "" },
		{ key : "country",          label : "Country",           type : "text", width : 14, hint : "Blank means Australia." },
		{ key : "client",           label : "Client?",           type : "text", width : 10, from : "clientChoices", hint : "Yes, Former or No. Include former clients: conflict checks only search people who are in the system." },
		{ key : "clientNumber",     label : "Client number",     type : "text", width : 14, hint : "Your existing number. Blank gives them the next new one." },
		{ key : "clientSince",      label : "Client since",      type : "date", width : 14, hint : "" },
		{ key : "clientUntil",      label : "Client until",      type : "date", width : 14, hint : "Former clients only." },
		{ key : "aliases",          label : "Other names",       type : "text", width : 24, hint : "Former names and aliases, separated by semicolons. Conflict checks search them." },
		{ key : "notes",            label : "Notes",             type : "text", width : 40, hint : "" }
	];

	variables.MATTER_COLUMNS = [
		{ key : "matterNumber", label : "Matter number",      type : "text", width : 16, hint : "Your existing number. Blank gives it the next new one." },
		{ key : "title",        label : "Title",              type : "text", width : 36, hint : "Required." },
		{ key : "clients",      label : "Client",             type : "text", width : 30, hint : "Required. The client number, or the name exactly as on the first sheet. Separate joint clients with semicolons." },
		{ key : "matterType",   label : "Matter type",        type : "text", width : 28, from : "matterTypes", hint : "One of the firm's matter types, set up beforehand." },
		{ key : "responsible",  label : "Responsible lawyer", type : "text", width : 24, from : "staff", hint : "One of the firm's staff, added beforehand." },
		{ key : "openedOn",     label : "Opened on",          type : "date", width : 14, hint : "Required. Day/month/year." },
		{ key : "status",       label : "Status",             type : "text", width : 12, from : "statuses", hint : "Open or On hold. Blank means open. Leave closed matters out." },
		{ key : "otherSide",    label : "Other side",         type : "text", width : 30, hint : "Names exactly as on the first sheet, separated by semicolons. Conflict checks can then find them." },
		{ key : "restricted",   label : "Restricted?",        type : "text", width : 12, from : "yesNo", hint : "Yes hides the matter from everyone except you and its responsible lawyer." },
		{ key : "description",  label : "Description",        type : "text", width : 40, hint : "" }
	];

	/* ---------------------------------------------------------------- write */

	/**
	 * The blank workbook, with this firm's own matter types and staff to pick from.
	 *
	 * @matterTypes names, as ImportPlanner reads them
	 * @staff       names, as ImportPlanner reads them
	 */
	binary function blank( required array matterTypes, required array staff ){
		var lists = {
			"kinds"             : [ "Person", "Organisation" ],
			"organisationTypes" : [ "Company", "Trust", "Partnership", "Association", "Government", "Other" ],
			"clientChoices"     : [ "Yes", "Former", "No" ],
			"statuses"          : [ "Open", "On hold" ],
			"yesNo"             : [ "Yes", "No" ],
			"matterTypes"       : arguments.matterTypes,
			"staff"             : arguments.staff
		};

		// The order they stand in on the Lists sheet.
		var listOrder = [ "kinds", "organisationTypes", "clientChoices", "statuses", "yesNo", "matterTypes", "staff" ];

		return variables.writer.write( [
			guideSheet(),
			dataSheet( variables.PEOPLE_SHEET, variables.PEOPLE_COLUMNS, lists, listOrder ),
			dataSheet( variables.MATTER_SHEET, variables.MATTER_COLUMNS, lists, listOrder ),
			listsSheet( lists, listOrder )
		] );
	}

	private struct function guideSheet(){
		var rows = [
			[ { text : "Bring your existing records into LegalCMS", style : "title" } ],
			[ { text : "1. Fill in ""#variables.PEOPLE_SHEET#"": one row for each person or organisation. Couples are two rows.", style : "wrapped" } ],
			[ { text : "2. Fill in ""#variables.MATTER_SHEET#"": one row for each matter that is still open.", style : "wrapped" } ],
			[ { text : "3. Save the file and upload it on the Import page. You see what would be added, and any mistakes, before anything is saved.", style : "wrapped" } ],
			[ { text : "Keep the headings as they are. Columns you do not need can stay empty. At most #numberFormat( this.MAX_ROWS )# rows on each sheet.", style : "wrapped" } ],
			[ { text : "Not brought in: closed matters, documents, deadlines, tasks, unpaid invoices and trust balances. Enter every open deadline by hand.", style : "wrapped" } ],
			[]
		];

		for ( var part in [ { name : variables.PEOPLE_SHEET, columns : variables.PEOPLE_COLUMNS }, { name : variables.MATTER_SHEET, columns : variables.MATTER_COLUMNS } ] ) {
			rows.append( [ { text : part.name, style : "heading" }, { text : "", style : "heading" } ] );

			for ( var column in part.columns ) {
				if ( len( column.hint ) ) {
					rows.append( [ { text : column.label & ": " & column.hint, style : "wrapped" } ] );
				}
			}

			rows.append( [] );
		}

		return { "name" : "How to fill this in", "frozen" : false, "columns" : [ { width : 110, style : "wrapped" } ], "rows" : rows, "validations" : [] };
	}

	private struct function dataSheet( required string name, required array columns, required struct lists, required array listOrder ){
		var heads  = [];
		var shape  = [];
		var checks = [];

		for ( var n = 1; n <= arguments.columns.len(); n++ ) {
			var column = arguments.columns[ n ];

			heads.append( { text : column.label, style : "heading" } );
			// Dates too: in a cell with a date format, Excel set to US dates turns a
			// typed 01/02/2020 into 2 January. As text it stays as typed.
			shape.append( { width : column.width, style : "text" } );

			if ( structKeyExists( column, "from" ) && arguments.lists[ column.from ].len() ) {
				var letters = variables.writer.columnLetters( arguments.listOrder.find( column.from ) );

				checks.append( { column : n, source : "Lists!$#letters#$1:$#letters#$#arguments.lists[ column.from ].len()#", lastRow : this.MAX_ROWS + 1 } );
			}
		}

		return { "name" : arguments.name, "frozen" : true, "columns" : shape, "rows" : [ heads ], "validations" : checks };
	}

	private struct function listsSheet( required struct lists, required array listOrder ){
		var longest = 0;
		var shape   = [];
		var rows    = [];

		for ( var name in arguments.listOrder ) {
			longest = max( longest, arguments.lists[ name ].len() );
			shape.append( { width : 28, style : "text" } );
		}

		for ( var r = 1; r <= longest; r++ ) {
			var cells = [];

			for ( var name in arguments.listOrder ) {
				cells.append( { text : arguments.lists[ name ].len() >= r ? arguments.lists[ name ][ r ] : "", style : "text" } );
			}

			rows.append( cells );
		}

		return { "name" : "Lists", "frozen" : false, "columns" : shape, "rows" : rows, "validations" : [] };
	}

	/* ----------------------------------------------------------------- read */

	/**
	 * The filled rows of a workbook.
	 *
	 * @return {
	 *     people  : [ { row, values : { every column key : text }, problems : [ { field, message } ] } ],
	 *     matters : [ the same ],
	 *     notes   : [ things about the whole file worth saying ]
	 * }
	 * @throws DataImports.InvalidFile when it is not our template or holds nothing
	 */
	struct function readFile( required string path ){
		var book    = variables.workbooks.read( arguments.path );
		var notes   = [];
		var people  = {};
		var matters = {};

		for ( var sheet in book.sheets ) {
			if ( trim( sheet.name ) == variables.PEOPLE_SHEET ) {
				people = sheet;
			} else if ( trim( sheet.name ) == variables.MATTER_SHEET ) {
				matters = sheet;
			}
		}

		if ( people.isEmpty() && matters.isEmpty() ) {
			refuse( "That workbook has no sheet called ""#variables.PEOPLE_SHEET#"" or ""#variables.MATTER_SHEET#"". Use the template, and keep its sheet names." );
		}

		var read = {
			"people"  : people.isEmpty() ? { rows : [], notes : [] } : rowsOf( people, variables.PEOPLE_COLUMNS, [ "kind" ], book.date1904 ),
			"matters" : matters.isEmpty() ? { rows : [], notes : [] } : rowsOf( matters, variables.MATTER_COLUMNS, [ "title", "clients", "openedOn" ], book.date1904 )
		};

		if ( read.people.rows.isEmpty() && read.matters.rows.isEmpty() ) {
			refuse( "There are no rows to import in that file." );
		}

		notes.append( read.people.notes, true );
		notes.append( read.matters.notes, true );

		return { "people" : read.people.rows, "matters" : read.matters.rows, "notes" : notes };
	}

	private struct function rowsOf( required struct sheet, required array columns, required array needed, required boolean date1904 ){
		var notes = [];
		var found = [];

		if ( arguments.sheet.rows.isEmpty() ) {
			return { "rows" : found, "notes" : notes };
		}

		var byLabel = {};

		for ( var column in arguments.columns ) {
			byLabel[ plain( column.label ) ] = column;
		}

		// The first row with anything in it holds the headings.
		var headings = arguments.sheet.rows[ 1 ].cells;
		var placed   = {};
		var keys     = {};

		for ( var position in headings ) {
			var label = plain( headings[ position ].text );

			if ( !structKeyExists( byLabel, label ) ) {
				notes.append( "The column ""#left( headings[ position ].text, 60 )#"" on ""#arguments.sheet.name#"" is not one of the template's, so it is not read." );
				continue;
			}

			if ( structKeyExists( keys, byLabel[ label ].key ) ) {
				refuse( "The column ""#byLabel[ label ].label#"" is on ""#arguments.sheet.name#"" twice. Remove one." );
			}

			placed[ position ]             = byLabel[ label ];
			keys[ byLabel[ label ].key ] = true;
		}

		for ( var key in arguments.needed ) {
			if ( !structKeyExists( keys, key ) ) {
				var missing = arguments.columns.filter( ( c ) => c.key == key )[ 1 ].label;

				refuse( "The column ""#missing#"" is missing from ""#arguments.sheet.name#"". Its headings must be the first row, as in the template." );
			}
		}

		for ( var i = 2; i <= arguments.sheet.rows.len(); i++ ) {
			var source   = arguments.sheet.rows[ i ];
			var values   = {};
			var problems = [];
			var filled   = false;

			for ( var column in arguments.columns ) {
				values[ column.key ] = "";
			}

			for ( var position in placed ) {
				if ( !structKeyExists( source.cells, position ) ) {
					continue;
				}

				var column = placed[ position ];
				var cell   = source.cells[ position ];

				filled = true;

				if ( cell.isError ) {
					problems.append( { "field" : column.key, "message" : "#column.label#: the cell holds an Excel error (#left( cell.text, 20 )#)." } );
					continue;
				}

				var tidied = tidy( cell, column, arguments.date1904 );

				if ( len( tidied.problem ) ) {
					problems.append( { "field" : column.key, "message" : "#column.label#: #tidied.problem#" } );
				} else {
					values[ column.key ] = tidied.text;
				}
			}

			if ( filled ) {
				found.append( { "row" : source.row, "values" : values, "problems" : problems } );
			}

			if ( found.len() > this.MAX_ROWS ) {
				refuse( "There are more than #numberFormat( this.MAX_ROWS )# rows on ""#arguments.sheet.name#"". Split the file, and import the people before the matters." );
			}
		}

		return { "rows" : found, "notes" : notes };
	}

	/** @return { text, problem } */
	private struct function tidy( required struct cell, required struct column, required boolean date1904 ){
		var text = arguments.cell.text;

		if ( arguments.column.type == "date" ) {
			return readDay( arguments.cell, arguments.date1904 );
		}

		if ( arguments.cell.isNumber ) {
			text = plainNumber( text );

			// Excel drops a leading zero from anything it takes for a number.
			if ( arguments.column.type == "digits" && reFind( "^[0-9]+$", text ) && len( text ) == arguments.column.digits - 1 ) {
				text = "0" & text;
			}
			if ( arguments.column.type == "phone" && reFind( "^[23478][0-9]{8}$", text ) ) {
				text = "0" & text;
			}
		}

		return { "text" : text, "problem" : "" };
	}

	/**
	 * A day as yyyy-mm-dd: from Excel's own day count, or typed as
	 * day/month/year or yyyy-mm-dd. Never month first, and never a two-digit
	 * year, which could be either century for a date of birth.
	 */
	private struct function readDay( required struct cell, required boolean date1904 ){
		var text = arguments.cell.text;

		if ( arguments.cell.isNumber ) {
			var days = int( val( text ) );

			// 1900 to 2199. Below 61 Excel's count is a day out: it thinks 1900 was a leap year.
			if ( days < 61 || days > 109574 ) {
				return { "text" : "", "problem" : """#left( text, 20 )#"" is not a date. Use day/month/year, such as 31/01/2024." };
			}

			var start = arguments.date1904 ? createDate( 1904, 1, 1 ) : createDate( 1899, 12, 30 );

			return { "text" : dateFormat( dateAdd( "d", days, start ), "yyyy-mm-dd" ), "problem" : "" };
		}

		var dayNo   = 0;
		var monthNo = 0;
		var yearNo  = 0;

		if ( reFind( "^[0-9]{4}-[0-9]{1,2}-[0-9]{1,2}( 00:00(:00)?)?$", text ) ) {
			var iso = listToArray( listFirst( text, " " ), "-" );

			yearNo  = val( iso[ 1 ] );
			monthNo = val( iso[ 2 ] );
			dayNo   = val( iso[ 3 ] );
		} else if ( reFind( "^[0-9]{1,2}[/.\-][0-9]{1,2}[/.\-][0-9]{4}$", text ) ) {
			var typed = listToArray( text, "/.-" );

			dayNo   = val( typed[ 1 ] );
			monthNo = val( typed[ 2 ] );
			yearNo  = val( typed[ 3 ] );
		}

		if ( yearNo < 1800 || monthNo < 1 || monthNo > 12 || dayNo < 1 || dayNo > daysInMonth( createDate( yearNo, monthNo, 1 ) ) ) {
			return { "text" : "", "problem" : """#left( text, 20 )#"" is not a date. Use day/month/year with a four-digit year, such as 31/01/2024." };
		}

		return { "text" : "#yearNo#-#numberFormat( monthNo, '00' )#-#numberFormat( dayNo, '00' )#", "problem" : "" };
	}

	/** Excel's stored number as a person would type it: "1234.0" and "1.234E3" are both 1234. */
	private string function plainNumber( required string text ){
		return createObject( "java", "java.math.BigDecimal" ).init( javacast( "string", arguments.text ) ).stripTrailingZeros().toPlainString();
	}

	/** A heading without case, spacing or punctuation, so "Client ?" is still "Client?". */
	private string function plain( required string label ){
		return lCase( reReplace( arguments.label, "[^A-Za-z0-9]", "", "all" ) );
	}

	private function refuse( required string message ){
		throw( type = "DataImports.InvalidFile", message = arguments.message, extendedInfo = "file" );
	}

}
