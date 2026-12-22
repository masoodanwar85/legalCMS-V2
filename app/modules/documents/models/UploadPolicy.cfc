/**
 * What may be uploaded as a document, and the checks on what arrives.
 *
 * An upload is distrusted in every part: the name, the extension, the type
 * the browser declared, and the bytes. (Ported from the hardened media
 * upload in the CMS project.)
 *
 * - **Extension allow-list.** The type we store and later send is taken from
 *   this table, never from the upload.
 * - **The bytes must match the extension.** A PDF starts `%PDF`; an image
 *   starts with its own signature; an Office file must be a real Office
 *   archive (its `[Content_Types].xml` and its own part folder), and one
 *   carrying macros (`vbaProject.bin`) is refused; text must have no NUL bytes.
 * - **Deliberately absent:** the old OLE2 Office formats (`doc`, `xls`,
 *   `ppt`), which are macro-capable and share one signature; `svg`, which can
 *   carry script; archives; executables.
 * - **Size cap**, the `maxUploadBytes` setting (25 MB by default).
 */
component singleton {

	property name="settings" inject="coldbox:moduleSettings:documents";

	variables.ZIP = [ "504B0304" ];

	variables.ALLOWED = {
		"pdf"  : { "mime" : "application/pdf", "signatures" : [ "25504446" ], "check" : "" },
		"docx" : { "mime" : "application/vnd.openxmlformats-officedocument.wordprocessingml.document", "signatures" : variables.ZIP, "check" : "word/" },
		"xlsx" : { "mime" : "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", "signatures" : variables.ZIP, "check" : "xl/" },
		"pptx" : { "mime" : "application/vnd.openxmlformats-officedocument.presentationml.presentation", "signatures" : variables.ZIP, "check" : "ppt/" },
		"png"  : { "mime" : "image/png", "signatures" : [ "89504E470D0A1A0A" ], "check" : "" },
		"jpg"  : { "mime" : "image/jpeg", "signatures" : [ "FFD8FF" ], "check" : "" },
		"jpeg" : { "mime" : "image/jpeg", "signatures" : [ "FFD8FF" ], "check" : "" },
		"txt"  : { "mime" : "text/plain", "signatures" : [], "check" : "text" },
		"csv"  : { "mime" : "text/csv", "signatures" : [], "check" : "text" }
	};

	array function extensions(){
		var found = structKeyArray( variables.ALLOWED );

		found.sort( "textnocase" );

		return found;
	}

	string function mimeOf( required string extension ){
		return variables.ALLOWED[ lCase( arguments.extension ) ].mime;
	}

	/** The uploader's file name, only ever shown: no path, no control characters. */
	string function cleanName( required string clientFile ){
		var name = reReplace( getFileFromPath( replace( arguments.clientFile, "\", "/", "all" ) ), "[[:cntrl:]]", "", "all" );

		name = trim( name );

		return len( name ) ? left( name, 255 ) : "document";
	}

	numeric function maxBytes(){
		return structKeyExists( variables.settings, "maxUploadBytes" ) ? val( variables.settings.maxUploadBytes ) : 26214400;
	}

	/**
	 * The extension of a staged upload, once its type, size and bytes pass.
	 *
	 * @throws Documents.InvalidFile naming what is wrong
	 */
	string function check( required string path, required string clientFile ){
		var extension = lCase( listLast( arguments.clientFile, "." ) );

		if ( !find( ".", arguments.clientFile ) || !structKeyExists( variables.ALLOWED, extension ) ) {
			throw(
				type         = "Documents.InvalidFile",
				message      = "That file type is not accepted. Accepted: #extensions().toList( ', ' )#.",
				extendedInfo = "file"
			);
		}

		var size = getFileInfo( arguments.path ).size;

		if ( size <= 0 ) {
			throw( type = "Documents.InvalidFile", message = "That file is empty.", extendedInfo = "file" );
		}

		if ( size > maxBytes() ) {
			throw(
				type         = "Documents.InvalidFile",
				message      = "That file is larger than the #numberFormat( maxBytes() / 1048576, '9' )# MB limit.",
				extendedInfo = "file"
			);
		}

		var spec = variables.ALLOWED[ extension ];

		if ( spec.signatures.len() ) {
			var head    = readHeadHex( arguments.path, 8 );
			var matched = false;

			for ( var signature in spec.signatures ) {
				if ( left( head, len( signature ) ) == signature ) {
					matched = true;
				}
			}

			if ( !matched ) {
				refuse( extension );
			}
		}

		if ( spec.check == "text" ) {
			if ( hasNulByte( arguments.path ) ) {
				refuse( extension );
			}
		} else if ( len( spec.check ) ) {
			checkOfficeArchive( arguments.path, spec.check, extension );
		}

		return extension;
	}

	/** An Office file must be the Office archive it claims, without macros. */
	private function checkOfficeArchive( required string path, required string folder, required string extension ){
		var hasTypes  = false;
		var hasFolder = false;
		var hasMacros = false;
		var archive   = "";

		try {
			archive = createObject( "java", "java.util.zip.ZipFile" ).init( arguments.path );

			var entries = archive.entries();

			while ( entries.hasMoreElements() ) {
				var name = entries.nextElement().getName();

				if ( name == "[Content_Types].xml" ) {
					hasTypes = true;
				}

				if ( left( name, len( arguments.folder ) ) == arguments.folder ) {
					hasFolder = true;
				}

				if ( findNoCase( "vbaProject.bin", name ) ) {
					hasMacros = true;
				}
			}
		} catch ( any e ) {
			refuse( arguments.extension );
		} finally {
			if ( !isSimpleValue( archive ) ) {
				archive.close();
			}
		}

		if ( hasMacros ) {
			throw(
				type         = "Documents.InvalidFile",
				message      = "Files with macros are not accepted. Save it without macros and upload it again.",
				extendedInfo = "file"
			);
		}

		if ( !hasTypes || !hasFolder ) {
			refuse( arguments.extension );
		}
	}

	/** Text has no NUL bytes; a binary file renamed `.txt` almost always does. */
	private boolean function hasNulByte( required string path ){
		var text = createObject( "java", "java.lang.String" ).init( fileReadBinary( arguments.path ), "ISO-8859-1" );

		return text.indexOf( javacast( "int", 0 ) ) >= 0;
	}

	private function refuse( required string extension ){
		throw(
			type         = "Documents.InvalidFile",
			message      = "That file is not a #uCase( arguments.extension )#, whatever it is named.",
			extendedInfo = "file"
		);
	}

	/** The first bytes as upper-case hex, read as binary. "" when unreadable. */
	private string function readHeadHex( required string path, required numeric bytes ){
		try {
			var stream = fileOpen( arguments.path, "readbinary" );

			try {
				return uCase( binaryEncode( fileRead( stream, arguments.bytes ), "hex" ) );
			} finally {
				fileClose( stream );
			}
		} catch ( any e ) {
			return "";
		}
	}

}
