/**
 * Reads and fills a template's text. Deliberately small: it can put an
 * approved field's value in, keep or drop a passage on a yes/no or on
 * whether a value is there, repeat a passage for each item of a list, and
 * pull in a clause. It cannot run code or reach the database.
 *
 *     {{matter.title}}                        a field (see MergeFields)
 *     {{input.executorName}}                  text typed at generation
 *     {{#if clients.many}} ... {{#else}} ... {{/if}}
 *     {{#unless matter.description}} ... {{/unless}}
 *     {{#each clients}}{{item.name}}{{/each}}  a list; `item.` fields inside
 *     {{clause:revocation}}                   the approved text of a clause
 *
 * A line holding only a block tag (`{{#if}}`, `{{/each}}` ...) leaves no
 * blank line behind. Text lines become paragraphs; a line starting `# ` or
 * `## ` becomes a heading.
 *
 * Every name is checked when the template is saved, so a template that would
 * fail at generation cannot be approved.
 */
component singleton {

	property name="fields" inject="MergeFields@documents";

	variables.ERROR = "Templates.InvalidTemplate";

	/**
	 * Parse and check a body.
	 *
	 * @allowClauses false for a clause's own text: clauses do not nest
	 * @return { tree, clauses : [ keys ] }
	 * @throws Templates.InvalidTemplate naming the tag and its line
	 */
	struct function parse( required string body, boolean allowClauses = true ){
		var tokens  = tokenize( collapseBlockLines( arguments.body ) );
		var root    = { "type" : "root", "children" : [] };
		var stack   = [ root ];
		var clauses = [];

		for ( var token in tokens ) {
			var current = stack[ stack.len() ];

			if ( token.type == "text" ) {
				appendNode( current, { "type" : "text", "text" : token.text } );
				continue;
			}

			var tag = trim( token.text );

			if ( reFind( "^##(if|unless) ", tag ) ) {
				var name = trim( listRest( tag, " " ) );
				var sort = sortOf( name, stack );

				if ( !len( sort ) ) {
					refuse( "There is no field called ""#name#"".", token.line );
				}

				var block = {
					"type"     : "if",
					"negate"   : left( tag, 7 ) == "##unless",
					"name"     : name,
					"children" : [],
					"otherwise" : [],
					"inElse"   : false,
					"closer"   : left( tag, 7 ) == "##unless" ? "/unless" : "/if",
					"line"     : token.line
				};

				appendNode( current, block );
				stack.append( block );
				continue;
			}

			if ( tag == "##else" ) {
				if ( current.type != "if" || current.inElse ) {
					refuse( "{{##else}} is not inside an {{##if}}.", token.line );
				}

				current.inElse = true;
				continue;
			}

			if ( reFind( "^##each ", tag ) ) {
				var listName = trim( listRest( tag, " " ) );

				if ( fields.sortOf( listName ) != "list" ) {
					refuse( """#listName#"" is not a list. Lists: #fields.listNames()#.", token.line );
				}

				if ( insideEach( stack ) ) {
					refuse( "A {{##each}} cannot be inside another.", token.line );
				}

				var loop = { "type" : "each", "name" : listName, "children" : [], "closer" : "/each", "line" : token.line };

				appendNode( current, loop );
				stack.append( loop );
				continue;
			}

			if ( tag == "/if" || tag == "/unless" || tag == "/each" ) {
				if ( stack.len() == 1 || current.closer != tag ) {
					refuse( "{{#tag#}} does not close anything open.", token.line );
				}

				stack.deleteAt( stack.len() );
				continue;
			}

			if ( reFind( "^clause:", tag ) ) {
				var key = lCase( trim( listRest( tag, ":" ) ) );

				if ( !arguments.allowClauses ) {
					refuse( "A clause cannot pull in another clause.", token.line );
				}

				if ( !reFind( "^[a-z0-9][a-z0-9-]{0,59}$", key ) ) {
					refuse( """#key#"" is not a clause key.", token.line );
				}

				if ( !clauses.find( key ) ) {
					clauses.append( key );
				}

				appendNode( current, { "type" : "clause", "key" : key } );
				continue;
			}

			var fieldSort = sortOf( tag, stack );

			if ( fieldSort == "list" ) {
				refuse( """#tag#"" is a list: use {{##each #tag#}}.", token.line );
			}

			if ( fieldSort == "flag" ) {
				refuse( """#tag#"" is a yes/no: use {{##if #tag#}}.", token.line );
			}

			if ( !len( fieldSort ) ) {
				refuse( "There is no field called ""#tag#"".", token.line );
			}

			appendNode( current, { "type" : "field", "name" : tag } );
		}

		if ( stack.len() > 1 ) {
			var open = stack[ stack.len() ];

			refuse( "{{##" & ( open.type == "each" ? "each" : ( open.negate ? "unless" : "if" ) ) & " #open.name#}} is never closed.", open.line );
		}

		return { "tree" : root, "clauses" : clauses };
	}

	/**
	 * Fill a parsed template.
	 *
	 * @values  as MergeFields.valuesFor builds them
	 * @clauses { key : parsed clause tree }
	 * @return  the filled text, lines separated by a line feed
	 */
	string function render( required struct parsed, required struct values, required struct clauses ){
		var out = createObject( "java", "java.lang.StringBuilder" ).init();

		renderNodes( arguments.parsed.tree.children, arguments.values, arguments.clauses, {}, out );

		return out.toString();
	}

	/** The filled text as paragraphs: [ { style : normal|heading1|heading2, text } ] */
	array function paragraphs( required string text ){
		var found = [];

		for ( var line in listToArray( replace( arguments.text, chr( 13 ), "", "all" ), chr( 10 ), true ) ) {
			// "## " and "# " (a # is written ## in a CFML string).
			if ( left( line, 3 ) == "#### " ) {
				found.append( { "style" : "heading2", "text" : mid( line, 4, len( line ) ) } );
			} else if ( left( line, 2 ) == "## " ) {
				found.append( { "style" : "heading1", "text" : mid( line, 3, len( line ) ) } );
			} else {
				found.append( { "style" : "normal", "text" : line } );
			}
		}

		while ( found.len() && !len( trim( found[ found.len() ].text ) ) ) {
			found.deleteAt( found.len() );
		}

		return found;
	}

	/* ------------------------------------------------------------ private */

	private function renderNodes(
		required array nodes,
		required struct values,
		required struct clauses,
		required struct item,
		required any out
	){
		for ( var node in arguments.nodes ) {
			switch ( node.type ) {
				case "text":
					arguments.out.append( node.text );
					break;

				case "field":
					arguments.out.append( valueText( node.name, arguments.values, arguments.item ) );
					break;

				case "if":
					var holds = truthy( node.name, arguments.values, arguments.item );

					if ( node.negate ) {
						holds = !holds;
					}

					renderNodes( holds ? node.children : node.otherwise, arguments.values, arguments.clauses, arguments.item, arguments.out );
					break;

				case "each":
					var list = structKeyExists( arguments.values, node.name ) && isArray( arguments.values[ node.name ] ) ? arguments.values[ node.name ] : [];

					for ( var entry in list ) {
						renderNodes( node.children, arguments.values, arguments.clauses, entry, arguments.out );
					}
					break;

				case "clause":
					if ( !structKeyExists( arguments.clauses, node.key ) ) {
						throw( type = variables.ERROR, message = "The clause ""#node.key#"" has no approved text." );
					}

					renderNodes( arguments.clauses[ node.key ].tree.children, arguments.values, arguments.clauses, arguments.item, arguments.out );
					break;
			}
		}
	}

	private string function valueText( required string name, required struct values, required struct item ){
		if ( left( arguments.name, 5 ) == "item." ) {
			var field = mid( arguments.name, 6, len( arguments.name ) );

			return structKeyExists( arguments.item, field ) && isSimpleValue( arguments.item[ field ] ) ? oneLine( arguments.item[ field ] ) : "";
		}

		// Only text fields reach here (a yes/no is refused as a field when parsed),
		// so a value is printed as it is: "yes" typed as an input stays "yes".
		if ( structKeyExists( arguments.values, arguments.name ) && isSimpleValue( arguments.values[ arguments.name ] ) ) {
			return oneLine( arguments.values[ arguments.name ] );
		}

		// An input not typed is left blank, never the tag itself.
		return "";
	}

	/**
	 * A value on one line: a line break in a typed value must not start a new
	 * paragraph, or a heading the template never had.
	 */
	private string function oneLine( required any given ){
		return reReplace( toString( arguments.given ), "[\r\n]+", " ", "all" );
	}

	private boolean function truthy( required string name, required struct values, required struct item ){
		var given = "";

		if ( left( arguments.name, 5 ) == "item." ) {
			var field = mid( arguments.name, 6, len( arguments.name ) );

			given = structKeyExists( arguments.item, field ) ? arguments.item[ field ] : "";
		} else if ( structKeyExists( arguments.values, arguments.name ) ) {
			given = arguments.values[ arguments.name ];
		}

		if ( isArray( given ) ) {
			return given.len() > 0;
		}

		if ( !isSimpleValue( given ) ) {
			return false;
		}

		// A yes/no field is its own answer; any other value holds when it is not blank.
		if ( fields.sortOf( arguments.name ) == "flag" ) {
			return isBoolean( given ) && given;
		}

		return len( trim( given ) ) > 0;
	}

	/** text, flag, list, input, item or "" */
	private string function sortOf( required string name, required array stack ){
		if ( left( arguments.name, 5 ) == "item." ) {
			var loop = innermostEach( arguments.stack );

			return !loop.isEmpty() && fields.isItemField( loop.name, mid( arguments.name, 6, len( arguments.name ) ) ) ? "item" : "";
		}

		return fields.sortOf( arguments.name );
	}

	private boolean function insideEach( required array stack ){
		return !innermostEach( arguments.stack ).isEmpty();
	}

	private struct function innermostEach( required array stack ){
		for ( var i = arguments.stack.len(); i >= 1; i-- ) {
			if ( arguments.stack[ i ].type == "each" ) {
				return arguments.stack[ i ];
			}
		}

		return {};
	}

	/** Add a node to a block, on its `else` side when the block is in it. */
	private function appendNode( required struct block, required struct node ){
		if ( arguments.block.type == "if" && arguments.block.inElse ) {
			arguments.block.otherwise.append( arguments.node );
		} else {
			arguments.block.children.append( arguments.node );
		}
	}

	/** A line that is only a block tag drops its line break. */
	private string function collapseBlockLines( required string body ){
		var lines = listToArray( replace( arguments.body, chr( 13 ), "", "all" ), chr( 10 ), true );
		var out   = createObject( "java", "java.lang.StringBuilder" ).init();

		for ( var i = 1; i <= lines.len(); i++ ) {
			var line = lines[ i ];

			if ( reFind( "^[ \t]*\{\{[ \t]*(##|/)[^{}]*\}\}[ \t]*$", line ) ) {
				out.append( trim( line ) );
			} else {
				out.append( line );

				if ( i < lines.len() ) {
					out.append( chr( 10 ) );
				}
			}
		}

		return out.toString();
	}

	/** [ { type : text|tag, text, line } ], counting lines as it goes. */
	private array function tokenize( required string body ){
		var tokens = [];
		var at     = 1;
		var line   = 1;
		var size   = len( arguments.body );

		while ( at <= size ) {
			var open = find( "{{", arguments.body, at );

			if ( open == 0 ) {
				tokens.append( { "type" : "text", "text" : mid( arguments.body, at, size - at + 1 ), "line" : line } );
				break;
			}

			if ( open > at ) {
				var plain = mid( arguments.body, at, open - at );

				tokens.append( { "type" : "text", "text" : plain, "line" : line } );
				line += listLen( plain, chr( 10 ), true ) - 1;
			}

			var close = find( "}}", arguments.body, open + 2 );

			if ( close == 0 ) {
				refuse( "A {{ is never closed with }}.", line );
			}

			var inner = mid( arguments.body, open + 2, close - open - 2 );

			if ( find( "{{", inner ) || find( chr( 10 ), inner ) ) {
				refuse( "A {{ is never closed with }}.", line );
			}

			tokens.append( { "type" : "tag", "text" : inner, "line" : line } );
			at = close + 2;
		}

		return tokens;
	}

	private function refuse( required string message, required numeric line ){
		throw( type = variables.ERROR, message = arguments.message & " (line #arguments.line#)", extendedInfo = "body" );
	}

}
