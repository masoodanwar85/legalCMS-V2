/**
 * Reads an email saved as a file in the internet's own format (.eml), as
 * Outlook on the web, the new Outlook, Gmail and Apple Mail save it.
 *
 * Works on text holding one character per byte (ISO-8859-1), so no part is
 * damaged by guessing a charset before its own header names one. Limits on
 * depth and on the number of parts keep a hostile file from running for ever.
 */
component singleton {

	property name="text" inject="EmailText@communications";

	variables.ERROR     = "Communications.InvalidEmail";
	variables.MAX_DEPTH = 20;
	variables.MAX_PARTS = 300;

	/**
	 * @return { subject, sentAt, messageId, people [ { role, name, address } ], body,
	 *           attachments [ { name, bytes, isInline, isMessage, isUnclear } ] }
	 * @throws Communications.InvalidEmail
	 */
	struct function read( required binary bytes ){
		var raw    = charsetEncode( arguments.bytes, "iso-8859-1" );
		var source = replace( raw, chr( 13 ) & chr( 10 ), chr( 10 ), "all" );
		// How many of the line ends lost a CR just then, so a file sent as plain text gets them back.
		var lost   = len( raw ) - len( source );
		var ends   = lost == 0 ? "lf" : ( lost == len( source ) - len( replace( source, chr( 10 ), "", "all" ) ) ? "crlf" : "mixed" );
		// Some mail programs export with a mailbox line above the headers.
		source = reReplace( source, "^(\xEF\xBB\xBF)?(From [^\n]*\n)?", "" );

		var state = { "html" : [], "attachments" : [], "parts" : 0, "lineEnds" : ends };
		var root  = splitPart( source );

		if ( !len( variables.text.headerOf( root.headers, "from" ) ) || !hasMailHeader( root.headers ) ) {
			throw( type = variables.ERROR, message = "That file is not an email.", extendedInfo = "file" );
		}

		if ( variables.text.headerOf( root.headers, "x-unsent" ) == "1" ) {
			throw( type = variables.ERROR, message = "That email is a draft that was never sent.", extendedInfo = "file" );
		}

		var body = walk( root, state, 1 ).words;

		markInline( state.attachments, state.html.toList( chr( 10 ) ) );

		return {
			"subject"     : variables.text.decodeHeader( variables.text.headerOf( root.headers, "subject" ) ),
			"sentAt"      : variables.text.parseDate( variables.text.headerOf( root.headers, "date" ) ),
			"messageId"   : variables.text.oneLine( variables.text.headerOf( root.headers, "message-id" ) ),
			"people"      : peopleOf( root.headers ),
			"body"        : body,
			"attachments" : state.attachments
		};
	}

	/** From, To, Cc and Bcc. Also used by MsgReader, for the headers Outlook keeps of an email it received. */
	array function peopleOf( required array headers ){
		var people = [];

		for ( var role in [ "from", "to", "cc", "bcc" ] ) {
			for ( var header in arguments.headers ) {
				if ( header.name != role ) {
					continue;
				}

				for ( var one in variables.text.parseAddresses( header.value ) ) {
					people.append( { "role" : role, "name" : one.name, "address" : one.address } );
				}
			}
		}

		return people;
	}

	/* =========================================================== internals */

	/**
	 * Read a part and those inside it. `state` is a struct, so passed by
	 * reference: the files found land in the caller's.
	 *
	 * @return { kind, words }: its content type, and its text to be read
	 */
	private struct function walk( required struct part, required struct state, required numeric depth ){
		arguments.state.parts++;

		if ( arguments.depth > variables.MAX_DEPTH || arguments.state.parts > variables.MAX_PARTS ) {
			throw( type = variables.ERROR, message = "That email has too many parts to read.", extendedInfo = "file" );
		}

		var type = variables.text.parseParams( variables.text.headerOf( arguments.part.headers, "content-type" ) );
		var kind = len( type.value ) ? type.value : "text/plain";

		if ( left( kind, 10 ) == "multipart/" && structKeyExists( type.params, "boundary" ) && len( type.params.boundary ) ) {
			var inside = [];

			for ( var piece in splitParts( arguments.part.body, type.params.boundary ) ) {
				inside.append( walk( splitPart( piece ), arguments.state, arguments.depth + 1 ) );
			}

			return { "kind" : kind, "words" : kind == "multipart/alternative" ? bestOf( inside ) : joined( inside ) };
		}

		var placing  = variables.text.parseParams( variables.text.headerOf( arguments.part.headers, "content-disposition" ) );
		var fileName = "";

		for ( var given in [ { from : placing.params, key : "filename" }, { from : type.params, key : "name" } ] ) {
			if ( !len( fileName ) && structKeyExists( given.from, given.key ) ) {
				fileName = given.from[ given.key ];
			}
		}

		var isFile = placing.value == "attachment" || len( fileName ) || left( kind, 5 ) != "text/";
		var isRaw  = !listFind( "base64,quoted-printable", encodingOf( arguments.part ) );

		if ( isFile && isRaw && arguments.state.lineEnds == "crlf" ) {
			arguments.part.body = replace( arguments.part.body, chr( 10 ), chr( 13 ) & chr( 10 ), "all" );
		}

		var bytes = decodeBody( arguments.part );

		if ( !isFile ) {
			var charset = structKeyExists( type.params, "charset" ) ? type.params.charset : "";
			var words   = variables.text.decodeBytes( bytes, charset );

			if ( kind == "text/html" ) {
				arguments.state.html.append( words );

				return { "kind" : kind, "words" : variables.text.htmlToText( words ) };
			}

			return { "kind" : kind, "words" : kind == "text/plain" ? variables.text.tidy( words ) : "" };
		}

		arguments.state.attachments.append( {
			"name"      : len( fileName ) ? fileName : nameFor( kind, arguments.state.attachments.len() + 1 ),
			"bytes"     : bytes,
			"contentId" : reReplace( variables.text.headerOf( arguments.part.headers, "content-id" ), "[<>\s]", "", "all" ),
			"isInline"  : false,
			"isMessage" : kind == "message/rfc822",
			// Its own line ends cannot be told from the email's, so a copy might not be exact.
			"isUnclear" : isRaw && arguments.state.lineEnds == "mixed"
		} );

		return { "kind" : kind, "words" : "" };
	}

	/** Of the same words sent in several forms: the plain one, unless it was left empty. */
	private string function bestOf( required array inside ){
		var best = "";

		for ( var one in arguments.inside ) {
			if ( len( one.words ) ) {
				if ( one.kind == "text/plain" ) {
					return one.words;
				}
				// The last form is the fullest (RFC 2046).
				best = one.words;
			}
		}

		return best;
	}

	private string function joined( required array inside ){
		return arguments.inside.map( ( one ) => one.words ).filter( ( words ) => len( words ) > 0 ).toList( chr( 10 ) & chr( 10 ) );
	}

	private string function encodingOf( required struct part ){
		return lCase( trim( variables.text.headerOf( arguments.part.headers, "content-transfer-encoding" ) ) );
	}

	/** @part one part of the message, headers and all */
	private struct function splitPart( required string part ){
		// A part may start with the blank line, when it has no headers.
		var gap = left( arguments.part, 1 ) == chr( 10 ) ? 1 : find( chr( 10 ) & chr( 10 ), arguments.part );

		if ( gap == 0 ) {
			return { "headers" : variables.text.parseHeaders( arguments.part ), "body" : "" };
		}

		var skip = left( arguments.part, 1 ) == chr( 10 ) ? 1 : 2;

		return {
			"headers" : gap > 1 ? variables.text.parseHeaders( left( arguments.part, gap - 1 ) ) : [],
			"body"    : mid( arguments.part, gap + skip, len( arguments.part ) )
		};
	}

	private array function splitParts( required string body, required string boundary ){
		var pieces = [];
		var source = chr( 10 ) & arguments.body;
		var marker = chr( 10 ) & "--" & arguments.boundary;
		var place  = find( marker, source );

		while ( place > 0 && pieces.len() <= variables.MAX_PARTS ) {
			var after = place + len( marker );

			// "--boundary--" ends the list.
			if ( mid( source, after, 2 ) == "--" ) {
				break;
			}

			var start = find( chr( 10 ), source, after );

			if ( start == 0 ) {
				break;
			}

			// From the line end itself, so a part with no headers still finds its marker.
			var next = find( marker, source, start );

			pieces.append( next ? mid( source, start + 1, max( 0, next - start - 1 ) ) : mid( source, start + 1, len( source ) ) );
			place = next;
		}

		return pieces;
	}

	private binary function decodeBody( required struct part ){
		switch ( encodingOf( arguments.part ) ) {
			case "base64":
				return variables.text.fromBase64( arguments.part.body );
			case "quoted-printable":
				return variables.text.fromQuotedPrintable( arguments.part.body );
			default:
				return variables.text.toBytes( arguments.part.body );
		}
	}

	private boolean function hasMailHeader( required array headers ){
		for ( var name in [ "date", "message-id", "received", "to", "mime-version" ] ) {
			if ( len( variables.text.headerOf( arguments.headers, name ) ) ) {
				return true;
			}
		}

		return false;
	}

	/**
	 * A picture the message shows in its own text (a logo in a signature) is
	 * marked, so it is not listed as something the sender attached.
	 */
	private function markInline( required any attachments, required string html ){
		for ( var file in arguments.attachments ) {
			file[ "isInline" ] = len( file.contentId ) > 0 && findNoCase( "cid:" & file.contentId, arguments.html ) > 0;
		}
	}

	private string function nameFor( required string kind, required numeric number ){
		if ( arguments.kind == "message/rfc822" ) {
			return "Forwarded email #arguments.number#.eml";
		}

		return arguments.kind == "text/calendar" ? "Invitation #arguments.number#.ics" : "Attachment #arguments.number#";
	}

}
