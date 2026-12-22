/**
 * Turns the pieces of an email into plain text: headers, address lists,
 * dates and HTML. Used for both kinds of email file (EmlReader, MsgReader).
 *
 * An email is untrusted input. Its HTML is never shown: it becomes text here,
 * and the original file is kept for anyone who needs the layout.
 */
component singleton {

	variables.MONTH_NAMES = "jan,feb,mar,apr,may,jun,jul,aug,sep,oct,nov,dec";

	// The zone names RFC 5322 still allows. Anything else must be +hhmm.
	variables.ZONE_OFFSETS = {
		"UT" : 0, "GMT" : 0, "UTC" : 0, "Z" : 0, "EST" : -300, "EDT" : -240, "CST" : -360,
		"CDT" : -300, "MST" : -420, "MDT" : -360, "PST" : -480, "PDT" : -420
	};

	/* ============================================================ headers */

	/**
	 * A header block as an array of { name (lower case), value }, with folded
	 * lines joined. `source` holds one character per byte (ISO-8859-1), so a
	 * header sent as raw UTF-8 can still be read.
	 */
	array function parseHeaders( required string source ){
		var found = [];

		// No real email comes near this, and joining folded lines is slow beyond it.
		if ( len( arguments.source ) > 1000000 ) {
			throw( type = "Communications.InvalidEmail", message = "That email's headers are too long to read.", extendedInfo = "file" );
		}

		for ( var line in listToArray( replace( arguments.source, chr( 13 ), "", "all" ), chr( 10 ) ) ) {
			if ( reFind( "^[ \t]", line ) ) {
				if ( found.len() ) {
					found[ found.len() ].value &= " " & trim( line );
				}
				continue;
			}

			var colon = find( ":", line );

			if ( colon > 1 && reFind( "^[!-9;-~]+[ \t]*:", line ) ) {
				found.append( {
					"name"  : lCase( trim( left( line, colon - 1 ) ) ),
					"value" : trim( mid( line, colon + 1, len( line ) ) )
				} );
			}
		}

		return found;
	}

	/** The first header of that name, or "". */
	string function headerOf( required array headers, required string name ){
		for ( var header in arguments.headers ) {
			if ( header.name == arguments.name ) {
				return header.value;
			}
		}

		return "";
	}

	/** A header's text, with any `=?charset?B?...?=` words decoded. */
	string function decodeHeader( required string raw ){
		var text  = arguments.raw;
		var out   = "";
		var place = 1;

		// Space between two encoded words is not part of the text (RFC 2047).
		text = reReplace( text, "(\?=)[ \t]+(?==\?[^?]+\?[bBqQ]\?)", "\1", "all" );

		while ( place <= len( text ) ) {
			var hit = reFind( "=\?([^?]+)\?([bBqQ])\?([^?]*)\?=", text, place, true );

			if ( hit.pos[ 1 ] == 0 ) {
				out &= rawText( mid( text, place, len( text ) ) );
				break;
			}

			if ( hit.pos[ 1 ] > place ) {
				out &= rawText( mid( text, place, hit.pos[ 1 ] - place ) );
			}

			var charset = listFirst( mid( text, hit.pos[ 2 ], hit.len[ 2 ] ), "*" );
			var isBase  = lCase( mid( text, hit.pos[ 3 ], 1 ) ) == "b";
			var encoded = hit.len[ 4 ] > 0 ? mid( text, hit.pos[ 4 ], hit.len[ 4 ] ) : "";
			var bytes   = isBase ? fromBase64( encoded ) : fromQuotedPrintable( replace( encoded, "_", " ", "all" ) );

			out  &= decodeBytes( bytes, charset );
			place = hit.pos[ 1 ] + hit.len[ 1 ];
		}

		return oneLine( out );
	}

	/**
	 * A structured header's value and parameters:
	 * `text/plain; charset="utf-8"` is { value : "text/plain", params : { charset : "utf-8" } }.
	 * Reads RFC 2231 names too (`filename*=UTF-8''...`, `filename*0=...`).
	 */
	struct function parseParams( required string raw ){
		var pieces  = splitOutsideQuotes( arguments.raw, ";" );
		var params  = {};
		var split   = {};
		var result  = { "value" : pieces.isEmpty() ? "" : lCase( trim( pieces[ 1 ] ) ), "params" : params };

		for ( var i = 2; i <= pieces.len(); i++ ) {
			var signAt = find( "=", pieces[ i ] );

			if ( signAt < 2 ) {
				continue;
			}

			var key   = lCase( trim( left( pieces[ i ], signAt - 1 ) ) );
			var given = unquote( trim( mid( pieces[ i ], signAt + 1, len( pieces[ i ] ) ) ) );
			var parts = reFind( "^([^*]+)\*([0-9]{1,3})?(\*)?$", key, 1, true );

			if ( parts.pos[ 1 ] == 0 ) {
				params[ key ] = decodeHeader( given );
				continue;
			}

			var base = mid( key, parts.pos[ 2 ], parts.len[ 2 ] );
			var slot = parts.len[ 3 ] > 0 ? val( mid( key, parts.pos[ 3 ], parts.len[ 3 ] ) ) : 0;

			if ( !structKeyExists( split, base ) ) {
				split[ base ] = {};
			}

			split[ base ][ slot ] = { "text" : given, "encoded" : right( key, 1 ) == "*" };
		}

		for ( var name in split ) {
			params[ name ] = joinContinued( split[ name ] );
		}

		return result;
	}

	/**
	 * The people in an address header, as { name, address }. A group with
	 * nobody in it ("undisclosed-recipients:;") gives none.
	 */
	array function parseAddresses( required string raw ){
		var found = [];

		for ( var piece in splitOutsideQuotes( arguments.raw, ",;" ) ) {
			var one = trim( piece );

			// The name of a group, "Family: a@example.test".
			if ( reFind( "^[^""<@]+:", one ) ) {
				one = trim( listRest( one, ":" ) );
			}

			if ( !len( one ) ) {
				continue;
			}

			var open    = find( "<", one );
			var shut    = open ? find( ">", one, open ) : 0;
			var address = one;
			var name    = "";

			if ( open && shut ) {
				address = mid( one, open + 1, shut - open - 1 );
				name    = open > 1 ? trim( left( one, open - 1 ) ) : "";
			} else if ( reFind( "\([^()]*\)\s*$", one ) ) {
				// The old form, "a@example.test (Ann Example)".
				name    = reReplace( one, "^.*\(([^()]*)\)\s*$", "\1" );
				address = trim( reReplace( one, "\([^()]*\)\s*$", "" ) );
			} else if ( !find( "@", one ) ) {
				address = "";
				name    = one;
			}

			found.append( person( decodeHeader( unquote( name ) ), address ) );
		}

		return found;
	}

	/** One person, tidied and cut to what the database holds. */
	struct function person( required string name, required string address ){
		var cleanAddress = left( lCase( reReplace( oneLine( arguments.address ), "\s", "", "all" ) ), 255 );
		var cleanName    = left( oneLine( arguments.name ), 255 );

		return { "name" : lCase( cleanName ) == cleanAddress ? "" : cleanName, "address" : cleanAddress };
	}

	/** An email date as `yyyy-mm-dd HH:nn:ss` in UTC, or "" when it is not one. */
	string function parseDate( required string raw ){
		var text = trim( reReplace( left( arguments.raw, 500 ), "\([^()]*\)", " ", "all" ) );
		var hit  = reFindNoCase(
			"([0-9]{1,2})[ -]+([a-z]{3})[a-z]*[ -]+([0-9]{4})[ ]+([0-9]{1,2}):([0-9]{2})(:([0-9]{2}))?[ ]*([+-][0-9]{4}|[a-z]{1,3})?",
			text,
			1,
			true
		);

		if ( hit.pos[ 1 ] == 0 ) {
			return "";
		}

		var monthNo = listFindNoCase( variables.MONTH_NAMES, mid( text, hit.pos[ 3 ], hit.len[ 3 ] ) );
		var zone    = hit.len[ 9 ] > 0 ? uCase( mid( text, hit.pos[ 9 ], hit.len[ 9 ] ) ) : "UTC";
		var minutes = 0;

		if ( reFind( "^[+-]", zone ) ) {
			minutes = ( val( mid( zone, 2, 2 ) ) * 60 + val( right( zone, 2 ) ) ) * ( left( zone, 1 ) == "-" ? -1 : 1 );
		} else if ( structKeyExists( variables.ZONE_OFFSETS, zone ) ) {
			minutes = variables.ZONE_OFFSETS[ zone ];
		}

		if ( monthNo == 0 ) {
			return "";
		}

		try {
			var stamp = createObject( "java", "java.time.LocalDateTime" ).of(
				javacast( "int", mid( text, hit.pos[ 4 ], 4 ) ),
				javacast( "int", monthNo ),
				javacast( "int", mid( text, hit.pos[ 2 ], hit.len[ 2 ] ) ),
				javacast( "int", mid( text, hit.pos[ 5 ], hit.len[ 5 ] ) ),
				javacast( "int", mid( text, hit.pos[ 6 ], hit.len[ 6 ] ) ),
				// 60 is a leap second, which a clock here cannot hold.
				javacast( "int", hit.len[ 8 ] > 0 ? min( 59, val( mid( text, hit.pos[ 8 ], hit.len[ 8 ] ) ) ) : 0 )
			);

			return left( replace( stamp.minusMinutes( javacast( "long", minutes ) ).toString() & ":00", "T", " " ), 19 );
		} catch ( any e ) {
			// 31 February, or 25 o'clock.
			return "";
		}
	}

	/* =============================================================== bytes */

	binary function fromBase64( required string encoded ){
		// The MIME decoder skips line ends and stray characters itself.
		var decoder = createObject( "java", "java.util.Base64" ).getMimeDecoder();

		try {
			return decoder.decode( toBytes( arguments.encoded ) );
		} catch ( any e ) {
			// Cut short, or padded in the middle: keep the whole groups before that.
			var clean = swap( listFirst( arguments.encoded & "=", "=" ), "[^A-Za-z0-9+/]", "" );

			return decoder.decode( toBytes( left( clean, len( clean ) - len( clean ) % 4 ) ) );
		}
	}

	/** @encoded one character per byte */
	binary function fromQuotedPrintable( required string encoded ){
		var source = swap( arguments.encoded, "=[ \t]*\r?\n", "" );

		// As a percent-encoded string, which Java decodes in one pass. A bare "="
		// is left as it is, as some senders write it.
		source = replace( replace( source, "%", "%25", "all" ), "+", "%2B", "all" );
		source = swap( source, "=([0-9A-Fa-f]{2})", "%$1" );

		return toBytes( createObject( "java", "java.net.URLDecoder" ).decode( javacast( "string", source ), "iso-8859-1" ) );
	}

	/** Text that holds one character per byte, back to those bytes. */
	binary function toBytes( required string text ){
		return charsetDecode( arguments.text, "iso-8859-1" );
	}

	/** Bytes as text in the charset the email names, or a sensible guess when it names one we lack. */
	string function decodeBytes( required binary bytes, string charset = "" ){
		var Charsets = createObject( "java", "java.nio.charset.Charset" );
		var name     = trim( arguments.charset );

		if ( !len( name ) || name == "us-ascii" ) {
			name = isUtf8( arguments.bytes ) ? "utf-8" : "windows-1252";
		}

		try {
			var chosen = Charsets.forName( javacast( "string", name ) );
		} catch ( any e ) {
			chosen = Charsets.forName( isUtf8( arguments.bytes ) ? "utf-8" : "windows-1252" );
		}

		return createObject( "java", "java.lang.String" ).init( arguments.bytes, chosen ).toString();
	}

	private boolean function isUtf8( required binary bytes ){
		try {
			createObject( "java", "java.nio.charset.Charset" )
				.forName( "utf-8" )
				.newDecoder()
				.decode( createObject( "java", "java.nio.ByteBuffer" ).wrap( arguments.bytes ) );

			return true;
		} catch ( any e ) {
			return false;
		}
	}

	/* ================================================================ text */

	/** HTML as readable text. Never as HTML: what comes out is only ever shown as text. */
	string function htmlToText( required string html ){
		var clean = cutUnseen( arguments.html );

		clean = swap( clean, "[ \t\r\n]+", " " );
		clean = swapTags( clean, "(?i)<(br|/p|/div|/tr|/li|/h[1-6]|/blockquote|hr|/table)\b[^>]*>", chr( 10 ) );
		clean = swapTags( clean, "(?i)<li\b[^>]*>", "- " );
		clean = swap( clean, "(?i)</t[dh]\s*>", chr( 9 ) );
		clean = swapTags( clean, "<[a-zA-Z/!?][^>]*>", "" );

		return tidy( decodeEntities( clean ) );
	}

	/** Line ends as LF, no control characters, no long runs of blank lines. */
	string function tidy( required string text ){
		var clean = swap( arguments.text, "\r\n?", chr( 10 ) );

		clean = swap( clean, "[\x00-\x08\x0B\x0C\x0E-\x1F]", "" );
		// Begins only where a run of spaces does, or a long one is tried from every space in it.
		clean = swap( clean, "(?<![ \t\u00A0])[ \t\u00A0]++(?=\n)", "" );
		clean = replace( clean, chr( 160 ), " ", "all" );
		clean = swap( clean, "\n{4,}", repeatString( chr( 10 ), 3 ) );

		return trim( clean );
	}

	string function oneLine( required string text ){
		return trim( reReplace( arguments.text, "[\x00-\x20]+", " ", "all" ) );
	}

	/* =========================================================== internals */

	/** A header with no encoded words: raw UTF-8 bytes where the sender put them there. */
	private string function rawText( required string text ){
		return reFind( "[^\x00-\x7F]", arguments.text ) && !reFind( "[^\x00-\xFF]", arguments.text )
			? decodeBytes( toBytes( arguments.text ) )
			: arguments.text;
	}

	/** Split on any of the characters, except inside "quotes", <angles> and (comments). */
	private array function splitOutsideQuotes( required string text, required string marks ){
		var pieces  = [];
		var current = createObject( "java", "java.lang.StringBuilder" ).init();
		var inQuote = false;
		var depth   = 0;
		var size    = len( arguments.text );

		for ( var i = 1; i <= size; i++ ) {
			var letter = mid( arguments.text, i, 1 );

			if ( letter == "\" && inQuote && i < size ) {
				current.append( letter & mid( arguments.text, i + 1, 1 ) );
				i++;
				continue;
			}

			if ( letter == """" ) {
				inQuote = !inQuote;
			} else if ( !inQuote && find( letter, "<(" ) ) {
				depth++;
			} else if ( !inQuote && find( letter, ">)" ) ) {
				depth = max( 0, depth - 1 );
			} else if ( !inQuote && depth == 0 && find( letter, arguments.marks ) ) {
				pieces.append( current.toString() );
				current = createObject( "java", "java.lang.StringBuilder" ).init();
				continue;
			}

			current.append( letter );
		}

		pieces.append( current.toString() );

		return pieces;
	}

	private string function unquote( required string text ){
		var inner = trim( arguments.text );

		if ( len( inner ) >= 2 && left( inner, 1 ) == """" && right( inner, 1 ) == """" ) {
			inner = len( inner ) == 2 ? "" : mid( inner, 2, len( inner ) - 2 );
			inner = reReplace( inner, "\\(.)", "\1", "all" );
		}

		return inner;
	}

	/** RFC 2231: a value sent in numbered pieces, some of them percent-encoded. */
	private string function joinContinued( required struct pieces ){
		var charset = "";
		var joined  = "";

		for ( var slot = 0; slot < 100 && structKeyExists( arguments.pieces, slot ); slot++ ) {
			var piece = arguments.pieces[ slot ];
			var text  = piece.text;

			if ( piece.encoded ) {
				if ( slot == 0 && reFind( "^[^']*'[^']*'", text ) ) {
					charset = left( text, find( "'", text ) - 1 );
					text    = reReplace( text, "^[^']*'[^']*'", "" );
				}

				// The same escapes as quoted-printable, written with % for =.
				text = toString( charsetEncode( fromQuotedPrintable( replace( replace( text, "=", "=3D", "all" ), "%", "=", "all" ) ), "iso-8859-1" ) );
			}

			joined &= text;
		}

		return oneLine( decodeBytes( toBytes( joined ), charset ) );
	}

	/**
	 * Replace by a Java pattern. ColdFusion's own reReplace leaves matches
	 * behind in a string of some megabytes, which a message with a file in it is.
	 */
	private string function swap( required string source, required string pattern, required string with ){
		return javacast( "string", arguments.source ).replaceAll( javacast( "string", arguments.pattern ), javacast( "string", arguments.with ) );
	}

	/**
	 * swap() for a pattern that ends at the next ">". Looks no further than the
	 * last one: past it, every "<" would be searched to the end for nothing.
	 */
	private string function swapTags( required string source, required string pattern, required string with ){
		var last = javacast( "string", arguments.source ).lastIndexOf( ">" ) + 1;

		if ( last == 0 ) {
			return arguments.source;
		}

		return swap( left( arguments.source, last ), arguments.pattern, arguments.with ) & mid( arguments.source, last + 1, len( arguments.source ) );
	}

	/**
	 * Drop what a reader of the message never sees: comments, and whole head,
	 * style, script and title elements. One pass forward, so the time does not
	 * grow with the square of the length.
	 */
	private string function cutUnseen( required string html ){
		var Pattern = createObject( "java", "java.util.regex.Pattern" );
		var opener  = Pattern.compile( "(?i)<(?:(head|style|script|title)\b|!--)" ).matcher( arguments.html );
		var out     = createObject( "java", "java.lang.StringBuilder" ).init();
		var closers = {};
		var last    = 0;
		var size    = len( arguments.html );

		while ( last < size && opener.find( javacast( "int", last ) ) ) {
			var name = opener.group( javacast( "int", 1 ) );
			var key  = isNull( name ) ? "comment" : lCase( name );

			if ( !structKeyExists( closers, key ) ) {
				closers[ key ] = {
					"matcher" : Pattern.compile( key == "comment" ? "-->" : "(?i)</#key#[^<>]*+>" ).matcher( arguments.html ),
					"none"    : false
				};
			}

			out.append( arguments.html, javacast( "int", last ), javacast( "int", opener.start() ) );

			if ( !closers[ key ].none && closers[ key ].matcher.find( javacast( "int", opener.end() ) ) ) {
				last = closers[ key ].matcher.end();
			} else {
				// Never closed: drop the mark alone, so the message is not lost with it.
				closers[ key ].none = true;
				out.append( key == "comment" ? "" : "<" & key );
				last = opener.end();
			}
		}

		if ( last < size ) {
			out.append( arguments.html, javacast( "int", last ), javacast( "int", size ) );
		}

		return out.toString();
	}

	private string function decodeEntities( required string source ){
		var hits = createObject( "java", "java.util.regex.Pattern" )
			.compile( "&##(?:([0-9]{1,7})|[xX]([0-9a-fA-F]{1,6}));" )
			.matcher( arguments.source );
		var out  = createObject( "java", "java.lang.StringBuilder" ).init();
		var last = 0;

		while ( hits.find() ) {
			var digits = hits.group( javacast( "int", 1 ) );
			var code   = isNull( digits ) ? inputBaseN( hits.group( javacast( "int", 2 ) ), 16 ) : val( digits );

			out.append( arguments.source, javacast( "int", last ), javacast( "int", hits.start() ) );

			if ( code > 0 && code <= 1114111 ) {
				out.appendCodePoint( javacast( "int", code ) );
			}

			last = hits.end();
		}

		out.append( arguments.source, javacast( "int", last ), javacast( "int", len( arguments.source ) ) );

		var text = out.toString();

		for ( var entity in [
			[ "&nbsp;", " " ], [ "&lt;", "<" ], [ "&gt;", ">" ], [ "&quot;", """" ], [ "&apos;", "'" ],
			[ "&lsquo;", chr( 8216 ) ], [ "&rsquo;", chr( 8217 ) ], [ "&ldquo;", chr( 8220 ) ], [ "&rdquo;", chr( 8221 ) ],
			[ "&ndash;", chr( 8211 ) ], [ "&mdash;", chr( 8212 ) ], [ "&hellip;", chr( 8230 ) ], [ "&bull;", chr( 8226 ) ],
			[ "&pound;", chr( 163 ) ], [ "&euro;", chr( 8364 ) ], [ "&copy;", chr( 169 ) ],
			// Last, so "&amp;lt;" becomes "&lt;" and not "<".
			[ "&amp;", "&" ]
		] ) {
			text = replace( text, entity[ 1 ], entity[ 2 ], "all" );
		}

		return text;
	}

}
