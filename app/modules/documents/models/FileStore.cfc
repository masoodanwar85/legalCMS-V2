/**
 * Where a document's bytes live: private storage, outside the webroot, under
 * a key we chose.
 *
 *     firm/<firm id>/<yyyy>/<mm>/<32 random hex>.<extension>
 *
 * The uploader's file name is never part of a path: it is kept only to show
 * and to name a download. A key read back from the database is checked
 * against that shape before it is turned into a path, so a bad row cannot
 * point a download anywhere else on disk.
 *
 * Local disk under `/storage/documents` (the `storageRoot` setting). An S3
 * store can stand in later behind the same three calls: `put`, `pathOf` and
 * `remove`.
 */
component singleton {

	property name="settings" inject="coldbox:moduleSettings:documents";

	variables.KEY_SHAPE = "^firm/[0-9]+/[0-9]{4}/[0-9]{2}/[a-f0-9]{32}\.[a-z0-9]{1,10}$";

	/**
	 * Move a checked file into storage.
	 *
	 * @source A staged file (moved) or the bytes of one (written).
	 * @return { storageKey, sha256, sizeBytes }
	 */
	struct function put( required numeric firmId, required any source, required string extension ){
		if ( !reFind( "^[a-z0-9]{1,10}$", arguments.extension ) ) {
			throw( type = "Documents.InvalidFile", message = "That file type is not accepted." );
		}

		var key    = "";
		var target = "";

		// A random name, tried again on the (vanishingly unlikely) collision:
		// a stored file is never overwritten.
		for ( var attempt = 1; attempt <= 5; attempt++ ) {
			key = "firm/" & int( arguments.firmId ) & "/" & dateFormat( now(), "yyyy" ) & "/" & dateFormat( now(), "mm" ) & "/"
				& randomHex() & "." & arguments.extension;
			target = pathOf( arguments.firmId, key );

			if ( !fileExists( target ) ) {
				break;
			}

			target = "";
		}

		if ( !len( target ) ) {
			throw( type = "Documents.StorageFailed", message = "Could not find a free storage name." );
		}

		ensureDirectory( getDirectoryFromPath( target ) );

		if ( isBinary( arguments.source ) ) {
			fileWrite( target, arguments.source );
		} else {
			fileMove( arguments.source, target );
		}

		return {
			"storageKey" : key,
			"sha256"     : hashFile( target ),
			"sizeBytes"  : getFileInfo( target ).size
		};
	}

	/**
	 * The absolute path of one of this firm's stored files.
	 *
	 * @throws Documents.StorageFailed for a key of the wrong shape, or under another firm's folder
	 */
	string function pathOf( required numeric firmId, required string storageKey ){
		if (
			!reFind( variables.KEY_SHAPE, arguments.storageKey )
			|| left( arguments.storageKey, len( "firm/#int( arguments.firmId )#/" ) ) != "firm/#int( arguments.firmId )#/"
		) {
			throw( type = "Documents.StorageFailed", message = "That storage key is not one of ours." );
		}

		return root() & "/" & arguments.storageKey;
	}

	/** Remove a stored file whose database rows were never written. */
	function remove( required numeric firmId, required string storageKey ){
		var path = pathOf( arguments.firmId, arguments.storageKey );

		if ( fileExists( path ) ) {
			fileDelete( path );
		}

		return this;
	}

	/**
	 * A new folder of its own for one request's upload, so two uploads with
	 * the same file name can never meet. Not under the firm folders. The
	 * caller removes it with `removeStaging`.
	 */
	string function newStagingDirectory(){
		var path = root() & "/.staging/" & randomHex();

		ensureDirectory( path );

		return path;
	}

	function removeStaging( required string path ){
		var base = root() & "/.staging/";

		// Only ever a folder this made.
		if ( left( arguments.path, len( base ) ) == base && reFind( "^[a-f0-9]{32}$", mid( arguments.path, len( base ) + 1, 999 ) ) && directoryExists( arguments.path ) ) {
			directoryDelete( arguments.path, true );
		}

		return this;
	}

	/** Lower-case hex SHA-256 of a file, read in blocks so a large file is not held in memory. */
	string function hashFile( required string path ){
		var digest = createObject( "java", "java.security.MessageDigest" ).getInstance( "SHA-256" );
		var stream = createObject( "java", "java.io.FileInputStream" ).init( arguments.path );
		var buffer = createObject( "java", "java.lang.reflect.Array" ).newInstance(
			createObject( "java", "java.lang.Byte" ).TYPE,
			65536
		);

		try {
			var count = stream.read( buffer );

			while ( count > 0 ) {
				digest.update( buffer, 0, count );
				count = stream.read( buffer );
			}
		} finally {
			stream.close();
		}

		return lCase( binaryEncode( digest.digest(), "hex" ) );
	}

	/** Lower-case hex SHA-256 of some bytes. */
	string function hashBytes( required binary bytes ){
		var digest = createObject( "java", "java.security.MessageDigest" ).getInstance( "SHA-256" );

		return lCase( binaryEncode( digest.digest( arguments.bytes ), "hex" ) );
	}

	private string function root(){
		var configured = structKeyExists( variables.settings, "storageRoot" ) ? variables.settings.storageRoot : "/storage/documents";

		var path = reReplace( expandPath( configured ), "[/\\]+$", "" );

		// Never under the webroot: a stored file must only be reachable through the API.
		if ( left( path, len( expandPath( "/" ) ) ) == expandPath( "/" ) ) {
			throw( type = "Documents.StorageMisplaced", message = "Document storage must be outside the webroot." );
		}

		return path;
	}

	private string function randomHex(){
		var bytes = createObject( "java", "java.lang.reflect.Array" ).newInstance(
			createObject( "java", "java.lang.Byte" ).TYPE,
			16
		);

		createObject( "java", "java.security.SecureRandom" ).init().nextBytes( bytes );

		return lCase( binaryEncode( bytes, "hex" ) );
	}

	private function ensureDirectory( required string path ){
		if ( !directoryExists( arguments.path ) ) {
			directoryCreate( arguments.path, true );
		}

		return this;
	}

}
