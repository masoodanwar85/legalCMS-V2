/**
 * Reads an email saved by Outlook for Windows (.msg).
 *
 * A .msg file is a small file system (Microsoft's Compound File format,
 * [MS-CFB]) holding one stream per property ([MS-OXMSG]). This reads only what
 * the record needs. ColdFusion's own Office libraries can do part of it, but
 * only where the server has the package that carries them.
 *
 * Every chain and tree is followed with a limit, and every offset is checked
 * by the buffer itself, so a damaged or hostile file is refused.
 */
component singleton {

	property name="text" inject="EmailText@communications";
	property name="eml"  inject="EmlReader@communications";

	variables.ERROR = "Communications.InvalidEmail";
	variables.MAGIC = "D0CF11E0A1B11AE1";

	// Chain markers in the allocation table are all above this.
	variables.LAST_SECTOR = 4294967290;
	variables.MAX_ENTRIES = 20000;
	variables.MAX_FILES   = 1000;

	// Property numbers, [MS-OXPROPS].
	variables.PROP = {
		messageClass : "001A", subject : "0037", sentTime : "0039", receivedTime : "0E06", messageFlags : "0E07",
		headers : "007D", body : "1000", html : "1013", messageId : "1035",
		senderName : "0C1A", senderType : "0C1E", senderEmail : "0C1F", senderSmtp : "5D01",
		onBehalfName : "0042", onBehalfType : "0064", onBehalfEmail : "0065", onBehalfSmtp : "5D02",
		personName : "3001", personType : "3002", personEmail : "3003", personSmtp : "39FE", personRole : "0C15",
		fileData : "3701", fileShortName : "3704", fileMethod : "3705", fileLongName : "3707", fileContentId : "3712",
		fileHidden : "7FFE", codePage : "3FFD", htmlCodePage : "3FDE"
	};

	boolean function looksLike( required binary bytes ){
		return arrayLen( arguments.bytes ) > 512 && uCase( left( binaryEncode( slice( arguments.bytes, 0, 8 ), "hex" ), 16 ) ) == variables.MAGIC;
	}

	/**
	 * @return as EmlReader.read
	 * @throws Communications.InvalidEmail
	 */
	struct function read( required binary bytes ){
		try {
			return readMessage( open( arguments.bytes ) );
		} catch ( "Communications.InvalidEmail" e ) {
			rethrow;
		} catch ( any e ) {
			// An offset past the end, or a chain that goes nowhere.
			throw( type = variables.ERROR, message = "That Outlook file is damaged and cannot be read.", extendedInfo = "file", detail = e.message );
		}
	}

	/* ============================================================= message */

	private struct function readMessage( required struct file ){
		var top   = childrenOf( arguments.file, arguments.file.entries[ 1 ] );
		var props = fixedProps( arguments.file, top, 32 );
		var page  = codePageOf( props );
		var kind  = lCase( textProp( arguments.file, top, variables.PROP.messageClass, page ) );

		// Outlook saves contacts, tasks and appointments as .msg too.
		if ( !reFind( "^(ipm\.note|report\.|ipm\.schedule\.meeting|ipm\.outlook\.recall)", kind ) ) {
			throw( type = variables.ERROR, message = "That Outlook file is not an email.", extendedInfo = "file" );
		}

		if ( bitAnd( numberProp( props, variables.PROP.messageFlags ), 8 ) ) {
			throw( type = variables.ERROR, message = "That email is a draft that was never sent.", extendedInfo = "file" );
		}

		var headers   = variables.text.parseHeaders( textProp( arguments.file, top, variables.PROP.headers, page ) );
		var html      = htmlOf( arguments.file, top, props, page );
		var body      = variables.text.tidy( textProp( arguments.file, top, variables.PROP.body, page ) );
		var sentAt    = timeProp( props, variables.PROP.sentTime );
		var messageId = textProp( arguments.file, top, variables.PROP.messageId, page );

		if ( !len( sentAt ) ) {
			sentAt = variables.text.parseDate( variables.text.headerOf( headers, "date" ) );
		}

		if ( !len( sentAt ) ) {
			sentAt = timeProp( props, variables.PROP.receivedTime );
		}

		if ( !len( trim( messageId ) ) ) {
			messageId = variables.text.headerOf( headers, "message-id" );
		}

		return {
			"subject"     : variables.text.oneLine( textProp( arguments.file, top, variables.PROP.subject, page ) ),
			"sentAt"      : sentAt,
			"messageId"   : variables.text.oneLine( messageId ),
			"people"      : peopleOf( arguments.file, top, headers, page ),
			"body"        : len( body ) ? body : variables.text.htmlToText( html ),
			"attachments" : attachmentsOf( arguments.file, top, html, page )
		};
	}

	private array function peopleOf( required struct file, required struct top, required array headers, required string page ){
		var found   = [];
		var fromTop = {};
		var written = variables.eml.peopleOf( arguments.headers );

		// The person it is from, which is not always who pressed Send.
		for ( var keys in [
			{ name : variables.PROP.onBehalfName, smtp : variables.PROP.onBehalfSmtp, email : variables.PROP.onBehalfEmail, type : variables.PROP.onBehalfType },
			{ name : variables.PROP.senderName, smtp : variables.PROP.senderSmtp, email : variables.PROP.senderEmail, type : variables.PROP.senderType }
		] ) {
			var one = personFrom( arguments.file, arguments.top, keys, arguments.page );

			if ( fromTop.isEmpty() || ( !len( fromTop.address ) && len( one.address ) ) ) {
				fromTop = one;
			}
		}

		// Inside one Exchange server the sender has no internet address in the
		// properties; the headers, when there are any, do.
		for ( var header in written ) {
			if ( header.role == "from" && !len( fromTop.address ) ) {
				fromTop = { "name" : len( header.name ) ? header.name : fromTop.name, "address" : header.address };
			}
		}

		if ( len( fromTop.name ) || len( fromTop.address ) ) {
			found.append( { "role" : "from", "name" : fromTop.name, "address" : fromTop.address } );
		}

		for ( var storage in storagesNamed( arguments.top, "__recip_version1.0_" ) ) {
			var inside = childrenOf( arguments.file, storage );
			var role   = numberProp( fixedProps( arguments.file, inside, 8 ), variables.PROP.personRole );
			var person = personFrom(
				arguments.file,
				inside,
				{ name : variables.PROP.personName, smtp : variables.PROP.personSmtp, email : variables.PROP.personEmail, type : variables.PROP.personType },
				arguments.page
			);

			if ( len( person.name ) || len( person.address ) ) {
				found.append( {
					"role"    : bitAnd( role, 15 ) == 3 ? "bcc" : ( bitAnd( role, 15 ) == 2 ? "cc" : "to" ),
					"name"    : person.name,
					"address" : person.address
				} );
			}
		}

		return found;
	}

	private struct function personFrom( required struct file, required struct inside, required struct keys, required string page ){
		var address = textProp( arguments.file, arguments.inside, arguments.keys.smtp, arguments.page );

		if ( !len( address ) ) {
			var given = textProp( arguments.file, arguments.inside, arguments.keys.email, arguments.page );

			// Otherwise an Exchange directory path, which means nothing outside that server.
			if ( find( "@", given ) && textProp( arguments.file, arguments.inside, arguments.keys.type, arguments.page ) != "EX" ) {
				address = given;
			}
		}

		return variables.text.person( unquoted( textProp( arguments.file, arguments.inside, arguments.keys.name, arguments.page ) ), address );
	}

	private array function attachmentsOf( required struct file, required struct top, required string html, required string page ){
		var found = [];

		for ( var storage in storagesNamed( arguments.top, "__attach_version1.0_" ) ) {
			var inside    = childrenOf( arguments.file, storage );
			var props     = fixedProps( arguments.file, inside, 8 );
			var name      = textProp( arguments.file, inside, variables.PROP.fileLongName, arguments.page );
			var contentId = reReplace( textProp( arguments.file, inside, variables.PROP.fileContentId, arguments.page ), "[<>\s]", "", "all" );
			var dataName  = "__substg1.0_#variables.PROP.fileData#0102";
			// Method 5 is another Outlook item, held as a storage and not as bytes.
			var isMessage = numberProp( props, variables.PROP.fileMethod ) == 5;

			if ( !len( name ) ) {
				name = textProp( arguments.file, inside, variables.PROP.fileShortName, arguments.page );
			}

			if ( !len( name ) ) {
				name = textProp( arguments.file, inside, variables.PROP.personName, arguments.page );
			}

			found.append( {
				"name"      : len( name ) ? variables.text.oneLine( name ) : "Attachment #found.len() + 1#",
				"bytes"     : structKeyExists( inside, dataName ) ? streamOf( arguments.file, inside[ dataName ] ) : variables.text.toBytes( "" ),
				"contentId" : contentId,
				"isInline"  : ( len( contentId ) && findNoCase( "cid:" & contentId, arguments.html ) > 0 ) || numberProp( props, variables.PROP.fileHidden ) == 1,
				"isMessage" : isMessage,
				"isUnclear" : false
			} );
		}

		return found;
	}

	private string function htmlOf( required struct file, required struct top, required struct props, required string page ){
		var name = "__substg1.0_#variables.PROP.html#0102";

		if ( !structKeyExists( arguments.top, name ) ) {
			return textProp( arguments.file, arguments.top, variables.PROP.html, arguments.page );
		}

		var declared = numberProp( arguments.props, variables.PROP.htmlCodePage );

		return variables.text.decodeBytes( streamOf( arguments.file, arguments.top[ name ] ), charsetOf( declared ) );
	}

	/* ========================================================== properties */

	/** A text property, stored as UTF-16 (001F) or in the file's code page (001E). */
	private string function textProp( required struct file, required struct inside, required string number, required string page ){
		var wide = "__substg1.0_#arguments.number#001F";
		var thin = "__substg1.0_#arguments.number#001E";

		if ( structKeyExists( arguments.inside, wide ) ) {
			return withoutNuls( charsetEncode( streamOf( arguments.file, arguments.inside[ wide ] ), "utf-16le" ) );
		}

		if ( structKeyExists( arguments.inside, thin ) ) {
			return withoutNuls( variables.text.decodeBytes( streamOf( arguments.file, arguments.inside[ thin ] ), arguments.page ) );
		}

		return "";
	}

	/**
	 * The fixed-size properties of a message, recipient or attachment, as
	 * property number -> its 8 value bytes, as two unsigned 32-bit numbers.
	 *
	 * @skip bytes before the first: 32 at the top, 8 in a recipient or attachment
	 */
	private struct function fixedProps( required struct file, required struct inside, required numeric skip ){
		var found = {};

		if ( !structKeyExists( arguments.inside, "__properties_version1.0" ) ) {
			return found;
		}

		var bytes  = streamOf( arguments.file, arguments.inside[ "__properties_version1.0" ] );
		var buffer = bufferOf( bytes );

		for ( var at = arguments.skip; at + 16 <= arrayLen( bytes ); at += 16 ) {
			var tag = right( "00000000" & uCase( formatBaseN( unsigned( buffer, at + 2, 2 ), 16 ) ), 4 );

			found[ tag ] = { "low" : unsigned( buffer, at + 8, 4 ), "high" : unsigned( buffer, at + 12, 4 ) };
		}

		return found;
	}

	private numeric function numberProp( required struct props, required string number ){
		return structKeyExists( arguments.props, arguments.number ) ? bitAnd( arguments.props[ arguments.number ].low % 65536, 65535 ) : 0;
	}

	/** A FILETIME (tenths of microseconds since 1601) as `yyyy-mm-dd HH:nn:ss` UTC, or "". */
	private string function timeProp( required struct props, required string number ){
		if ( !structKeyExists( arguments.props, arguments.number ) ) {
			return "";
		}

		var given = arguments.props[ arguments.number ];

		if ( given.high == 0 ) {
			return "";
		}

		var Big     = createObject( "java", "java.math.BigInteger" );
		var ticks   = Big.valueOf( javacast( "long", given.high ) ).shiftLeft( javacast( "int", 32 ) ).add( Big.valueOf( javacast( "long", given.low ) ) );
		var seconds = ticks.divide( Big.valueOf( javacast( "long", 10000000 ) ) ).longValue() - 11644473600;
		var stamp   = createObject( "java", "java.time.Instant" ).ofEpochSecond( javacast( "long", seconds ) ).toString();

		// "2026-12-20T03:04:05Z". A year of more than four digits is nonsense.
		return reFind( "^[0-9]{4}-", stamp ) ? left( replace( stamp, "T", " " ), 19 ) : "";
	}

	private string function codePageOf( required struct props ){
		return charsetOf( numberProp( arguments.props, variables.PROP.codePage ) );
	}

	private string function charsetOf( required numeric codePage ){
		switch ( arguments.codePage ) {
			case 0:     return "";
			case 65001: return "utf-8";
			case 20127: return "us-ascii";
			case 28591: return "iso-8859-1";
			case 932:   return "windows-31j";
			case 936:   return "gbk";
			case 949:   return "x-windows-949";
			case 950:   return "big5";
			case 50220: return "iso-2022-jp";
			default:    return "windows-" & arguments.codePage;
		}
	}

	/* ======================================================= compound file */

	/** @return { bytes, buffer, shift, fat, miniShift, miniFat, miniStream, cutoff, entries } */
	private struct function open( required binary bytes ){
		if ( !looksLike( arguments.bytes ) ) {
			throw( type = variables.ERROR, message = "That file is not an Outlook email.", extendedInfo = "file" );
		}

		var buffer = bufferOf( arguments.bytes );
		var file   = {
			"bytes"      : arguments.bytes,
			"buffer"     : buffer,
			"size"       : arrayLen( arguments.bytes ),
			"sectorSize" : 2 ^ unsigned( buffer, 30, 2 ),
			"miniSize"   : 2 ^ unsigned( buffer, 32, 2 ),
			"cutoff"     : unsigned( buffer, 56, 4 ),
			"given"      : 0
		};

		if ( !listFind( "512,4096", file.sectorSize ) || file.miniSize != 64 ) {
			throw( type = variables.ERROR, message = "That Outlook file is damaged and cannot be read.", extendedInfo = "file" );
		}

		file[ "fat" ]        = bufferOf( joinSectors( file, fatSectors( file ) ) );
		file[ "entries" ]    = readEntries( chain( file, unsigned( buffer, 48, 4 ), 0 ) );
		file[ "miniFat" ]    = bufferOf( unsigned( buffer, 64, 4 ) ? chain( file, unsigned( buffer, 60, 4 ), 0 ) : variables.text.toBytes( "" ) );
		file[ "miniStream" ] = file.entries[ 1 ].size > 0 ? chain( file, file.entries[ 1 ].start, file.entries[ 1 ].size ) : variables.text.toBytes( "" );

		return file;
	}

	/** Which sectors hold the allocation table: 109 in the header, the rest in a chain of their own. */
	private array function fatSectors( required struct file ){
		var found = [];

		for ( var i = 0; i < 109; i++ ) {
			var sector = unsigned( arguments.file.buffer, 76 + i * 4, 4 );

			if ( sector < variables.LAST_SECTOR ) {
				found.append( sector );
			}
		}

		var next  = unsigned( arguments.file.buffer, 68, 4 );
		var count = unsigned( arguments.file.buffer, 72, 4 );
		var slots = arguments.file.sectorSize / 4 - 1;

		for ( var step = 0; step < min( count, 1000 ) && next < variables.LAST_SECTOR; step++ ) {
			var at = ( next + 1 ) * arguments.file.sectorSize;

			for ( var i = 0; i < slots; i++ ) {
				var sector = unsigned( arguments.file.buffer, at + i * 4, 4 );

				if ( sector < variables.LAST_SECTOR ) {
					found.append( sector );
				}
			}

			if ( found.len() * arguments.file.sectorSize > arguments.file.size ) {
				break;
			}

			next = unsigned( arguments.file.buffer, at + slots * 4, 4 );
		}

		// Each sector is listed once, so more than the file has is a loop.
		if ( found.len() > ceiling( arguments.file.size / arguments.file.sectorSize ) ) {
			throw( type = "Communications.Damaged", message = "The allocation table is longer than the file." );
		}

		return found;
	}

	private binary function joinSectors( required struct file, required array sectors ){
		var out = createObject( "java", "java.io.ByteArrayOutputStream" ).init();

		for ( var sector in arguments.sectors ) {
			out.write(
				arguments.file.bytes,
				javacast( "int", ( sector + 1 ) * arguments.file.sectorSize ),
				javacast( "int", arguments.file.sectorSize )
			);
		}

		return out.toByteArray();
	}

	/** The bytes of a chain of sectors. @wanted 0 for all of them */
	private binary function chain( required struct file, required numeric start, required numeric wanted ){
		var out    = createObject( "java", "java.io.ByteArrayOutputStream" ).init();
		var sector = arguments.start;
		var most   = ceiling( arguments.file.size / arguments.file.sectorSize ) + 1;
		var steps  = 0;
		var got    = 0;

		while ( sector < variables.LAST_SECTOR && ( arguments.wanted == 0 || got < arguments.wanted ) ) {
			if ( ++steps > most ) {
				throw( type = "Communications.Damaged", message = "A chain of sectors loops." );
			}

			var at   = ( sector + 1 ) * arguments.file.sectorSize;
			// The last sector of a file may be cut short.
			var take = min( arguments.file.sectorSize, arguments.file.size - at );

			if ( take <= 0 ) {
				throw( type = "Communications.Damaged", message = "A sector is past the end." );
			}

			if ( arguments.wanted > 0 ) {
				take = min( take, arguments.wanted - got );
			}

			out.write( arguments.file.bytes, javacast( "int", at ), javacast( "int", take ) );
			got   += take;
			sector = unsigned( arguments.file.fat, sector * 4, 4 );
		}

		return out.toByteArray();
	}

	/** A stream's bytes, from the small-stream area when it is short. */
	private binary function streamOf( required struct file, required struct entry ){
		if ( arguments.entry.size == 0 ) {
			return variables.text.toBytes( "" );
		}

		if ( arguments.entry.size > arguments.file.size ) {
			throw( type = "Communications.Damaged", message = "A stream is longer than the file." );
		}

		// Many entries may name the same bytes. Read honestly, a file gives out
		// its own size a few times over (a name is asked for more than once).
		arguments.file.given += arguments.entry.size;

		if ( arguments.file.given > arguments.file.size * 4 ) {
			throw( type = "Communications.Damaged", message = "Its streams overlap." );
		}

		if ( arguments.entry.size >= arguments.file.cutoff ) {
			return chain( arguments.file, arguments.entry.start, arguments.entry.size );
		}

		var out    = createObject( "java", "java.io.ByteArrayOutputStream" ).init();
		var sector = arguments.entry.start;
		var got    = 0;

		while ( got < arguments.entry.size ) {
			var take = min( arguments.file.miniSize, arguments.entry.size - got );

			out.write( arguments.file.miniStream, javacast( "int", sector * arguments.file.miniSize ), javacast( "int", take ) );
			got += take;

			if ( got < arguments.entry.size ) {
				sector = unsigned( arguments.file.miniFat, sector * 4, 4 );
			}
		}

		return out.toByteArray();
	}

	private array function readEntries( required binary directory ){
		var entries = [];
		var buffer  = bufferOf( arguments.directory );
		var total   = min( int( arrayLen( arguments.directory ) / 128 ), variables.MAX_ENTRIES );

		for ( var i = 0; i < total; i++ ) {
			var at     = i * 128;
			var length = min( 64, unsigned( buffer, at + 64, 2 ) );

			entries.append( {
				"name"  : length > 2 ? charsetEncode( slice( arguments.directory, at, length - 2 ), "utf-16le" ) : "",
				"kind"  : unsigned( buffer, at + 66, 1 ),
				"left"  : unsigned( buffer, at + 68, 4 ),
				"right" : unsigned( buffer, at + 72, 4 ),
				"child" : unsigned( buffer, at + 76, 4 ),
				"start" : unsigned( buffer, at + 116, 4 ),
				"size"  : unsigned( buffer, at + 120, 4 )
			} );
		}

		return entries;
	}

	/** What is directly inside a storage, by name. */
	private struct function childrenOf( required struct file, required struct storage ){
		var found   = {};
		var waiting = [ arguments.storage.child ];
		var seen    = {};

		while ( waiting.len() ) {
			var number = waiting[ waiting.len() ];

			waiting.deleteAt( waiting.len() );

			if ( number >= arguments.file.entries.len() || structKeyExists( seen, number ) ) {
				continue;
			}

			seen[ number ] = true;

			var entry = arguments.file.entries[ number + 1 ];

			found[ entry.name ] = entry;
			waiting.append( entry.left );
			waiting.append( entry.right );
		}

		return found;
	}

	/** The numbered storages of one kind, in order. */
	private array function storagesNamed( required struct inside, required string prefix ){
		var names = [];

		for ( var name in arguments.inside ) {
			if ( left( name, len( arguments.prefix ) ) == arguments.prefix && arguments.inside[ name ].kind == 1 ) {
				names.append( name );
			}
		}

		names.sort( "textnocase" );

		if ( names.len() > variables.MAX_FILES ) {
			throw( type = variables.ERROR, message = "That email has too many people or attachments to read.", extendedInfo = "file" );
		}

		var found = [];

		for ( var name in names ) {
			found.append( arguments.inside[ name ] );
		}

		return found;
	}

	/* =============================================================== bytes */

	private any function bufferOf( required binary bytes ){
		return createObject( "java", "java.nio.ByteBuffer" )
			.wrap( arguments.bytes )
			.order( createObject( "java", "java.nio.ByteOrder" ).LITTLE_ENDIAN );
	}

	/** An unsigned little-endian number of 1, 2 or 4 bytes. */
	private numeric function unsigned( required any buffer, required numeric at, required numeric size ){
		var place = javacast( "int", arguments.at );
		var limit = 256 ^ arguments.size;
		var value = 0;

		switch ( arguments.size ) {
			case 1:  value = arguments.buffer.get( place );      break;
			case 2:  value = arguments.buffer.getShort( place ); break;
			default: value = arguments.buffer.getInt( place );
		}

		return value < 0 ? value + limit : value;
	}

	private binary function slice( required binary bytes, required numeric from, required numeric size ){
		var out = createObject( "java", "java.io.ByteArrayOutputStream" ).init();

		out.write( arguments.bytes, javacast( "int", arguments.from ), javacast( "int", arguments.size ) );

		return out.toByteArray();
	}

	private string function withoutNuls( required string given ){
		return reReplace( arguments.given, "\x00", "", "all" );
	}

	/** Outlook often stores a name as 'a@example.test', with the quotes. */
	private string function unquoted( required string name ){
		return reReplace( trim( arguments.name ), "^'(.*)'$", "\1" );
	}

}
