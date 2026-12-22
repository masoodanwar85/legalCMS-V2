/**
 * A firm's own copy of all its data: a ZIP with every table that has a
 * `firm_id`, as JSON, the firm's stored files, and a README.
 *
 * Generic on purpose. Tables are found from the database's own schema, so
 * Core depends on no module and a module added later is exported without a
 * change here. Files come from providers modules register with
 * FirmExportRegistry.
 *
 * What is left out is decided here, by column, not by each module: password
 * hashes, token hashes, two-step secrets, recovery codes and reset links are
 * the firm's users' credentials, not the firm's data, and a copy of them in a
 * ZIP on someone's laptop is a copy of everyone's sign-in.
 *
 * Built in a background thread, a page of rows at a time, so a large firm
 * neither times out a request nor fills memory. The file is private, can be
 * downloaded only by the person who asked for it, and is deleted after
 * KEEP_HOURS. The row stays as the record of who exported when.
 */
component singleton {

	property name="repository"   inject="FirmExportRepository@core";
	property name="registry"     inject="FirmExportRegistry@core";
	property name="firmRepo"     inject="FirmRepository@core";
	property name="log"          inject="logbox:logger:{this}";

	variables.ROOT       = "/storage/exports";
	variables.KEEP_HOURS = 24;
	variables.PAGE_SIZE  = 1000;

	// Whole tables that hold only credentials or the exports themselves.
	variables.SKIP_TABLES = [ "auth_challenges", "password_resets", "firm_exports" ];

	// Any column with one of these names, in any table.
	variables.SKIP_COLUMN_SHAPE = "^(password_hash|token_hash|code_hash|secret_encrypted)$|(^|_)(secret|password)(_|$)";

	/**
	 * Start an export. Returns at once; the file is built in the background.
	 *
	 * @firmId From TenantContext, on the request thread.
	 * @return the new export's id.
	 * @throws Export.AlreadyExists when one is still being built for this firm.
	 * @throws Export.InvalidRequest when a module's guard refuses this person.
	 */
	numeric function start( required numeric firmId, required numeric userId ){
		refuseIfGuarded( arguments.firmId, arguments.userId );

		if ( repository.hasUnfinished( arguments.firmId, staleBefore() ) ) {
			throw( type = "Export.AlreadyExists", message = "An export of this firm is already being made. Wait for it to finish." );
		}

		var exportId = repository.create( arguments.firmId, arguments.userId );
		var name     = "firm-export-#arguments.firmId#-#exportId#-#createUUID()#";

		cfthread( name = name, action = "run", exportId = exportId, firmId = arguments.firmId ) {
			// No request around this thread to time out, but say so: a large
			// firm can take a while.
			cfsetting( requestTimeout = 3600 );
			build( attributes.exportId, attributes.firmId );
		}

		return exportId;
	}

	/**
	 * Build the ZIP. Public so a spec can run it in the foreground; it is
	 * otherwise called only from start()'s thread.
	 */
	function build( required numeric exportId, required numeric firmId ){
		var key    = "firm/#int( arguments.firmId )#/#randomHex()#.zip";
		var target = pathOf( key );
		var zip    = "";
		var stream = "";

		try {
			repository.setStatus( arguments.firmId, arguments.exportId, "running" );
			ensureDirectory( getDirectoryFromPath( target ) );

			stream = createObject( "java", "java.io.FileOutputStream" ).init( target );
			zip    = createObject( "java", "java.util.zip.ZipOutputStream" ).init( createObject( "java", "java.io.BufferedOutputStream" ).init( stream ) );

			var counts = {};

			counts[ "firms" ] = writeTable( zip, "firms", "id", arguments.firmId );

			for ( var table in repository.firmTables() ) {
				if ( variables.SKIP_TABLES.findNoCase( table ) ) {
					continue;
				}
				counts[ table ] = writeTable( zip, table, "firm_id", arguments.firmId );
			}

			var files = writeFiles( zip, arguments.firmId );

			writeEntry( zip, "README.txt", readme( arguments.firmId, counts, files ) );

			zip.close();

			var summary = { "tables" : counts, "files" : files };

			repository.setStatus( arguments.firmId, arguments.exportId, "ready", {
				"storage_key"  : key,
				"size_bytes"   : getFileInfo( target ).size,
				"summary"      : { value : serializeJSON( summary ), cfsqltype : "cf_sql_longvarchar" },
				"completed_at" : { value : now(), cfsqltype : "cf_sql_timestamp" },
				"expires_at"   : { value : dateAdd( "h", variables.KEEP_HOURS, now() ), cfsqltype : "cf_sql_timestamp" }
			} );
		} catch ( any e ) {
			try {
				if ( isObject( zip ) ) {
					zip.close();
				}
			} catch ( any ignored ) {
				// Closing a stream that failed half-way can fail too.
			}

			if ( fileExists( target ) ) {
				fileDelete( target );
			}

			log.error( "Export [#arguments.exportId#] of firm [#arguments.firmId#] failed: #e.message# #e.detail#", e );

			repository.setStatus( arguments.firmId, arguments.exportId, "failed", { "error" : "The export could not be made. Try again, or ask for help." } );
		}

		return this;
	}

	/** Exports of this firm, newest first, each marked whether this user may download it. */
	array function list( required numeric firmId, required numeric userId ){
		var out = [];

		for ( var row in repository.listForFirm( arguments.firmId ) ) {
			out.append( present( row, arguments.userId ) );
		}

		return out;
	}

	/** @return the export, or an empty struct when it is not this firm's. */
	struct function findForUser( required numeric firmId, required numeric userId, required numeric exportId ){
		var row = repository.findForFirm( arguments.firmId, arguments.exportId );

		return row.isEmpty() ? {} : present( row, arguments.userId );
	}

	/**
	 * The file to send, for the person who asked for it only.
	 *
	 * @return { path, name }, or an empty struct for anything they may not
	 *         have: another firm's, someone else's, not ready, expired.
	 */
	struct function fileFor( required numeric firmId, required numeric userId, required numeric exportId ){
		// Again here: a wall put up after the export was made still holds.
		refuseIfGuarded( arguments.firmId, arguments.userId );

		var row = repository.findForFirm( arguments.firmId, arguments.exportId );

		if ( row.isEmpty() || row.requested_by != arguments.userId || row.status != "ready" || !isDate( row.expires_at ) || dateCompare( row.expires_at, now() ) <= 0 ) {
			return {};
		}

		var path = pathOf( row.storage_key );

		if ( !fileExists( path ) ) {
			return {};
		}

		var firm = firmRepo.findById( arguments.firmId );

		return { "path" : path, "name" : "#firm.getSlug()#-export-#dateFormat( row.completed_at, 'yyyy-mm-dd' )#.zip" };
	}

	/** Delete files past their time, and fail exports that died. Run hourly by the scheduler. @return how many deleted. */
	numeric function purgeExpired(){
		var done = 0;

		repository.failStale( staleBefore() );

		for ( var row in repository.findExpired() ) {
			try {
				var path = pathOf( row.storage_key );

				if ( fileExists( path ) ) {
					fileDelete( path );
				}

				repository.setStatus( row.firm_id, row.id, "expired" );
				done++;
			} catch ( any e ) {
				log.error( "Could not delete expired export [#row.id#]: #e.message#" );
			}
		}

		return done;
	}

	/* ---------------------------------------------------------------------- */

	/** @throws Export.InvalidRequest when a module's guard (ethical walls) refuses this person. */
	private function refuseIfGuarded( required numeric firmId, required numeric userId ){
		var reason = registry.refusalFor( arguments.firmId, arguments.userId );

		if ( len( reason ) ) {
			throw( type = "Export.InvalidRequest", message = reason );
		}
	}

	/** Unfinished exports not touched since this died with their thread: the thread's own timeout is an hour. */
	private date function staleBefore(){
		return dateAdd( "h", -2, now() );
	}

	/** One table as a JSON array, written a page at a time. @return the row count. */
	private numeric function writeTable( required any zip, required string table, required string idColumn, required numeric firmId ){
		var columns = [];
		var names   = [];

		for ( var column in repository.columnsOf( arguments.table ) ) {
			if ( !reFindNoCase( variables.SKIP_COLUMN_SHAPE, column.name ) && !registry.isPrivate( arguments.table, column.name ) ) {
				columns.append( column );
				names.append( column.name );
			}
		}

		var orderBy = repository.keyOf( arguments.table );
		var total   = 0;
		var offset  = 0;

		arguments.zip.putNextEntry( createObject( "java", "java.util.zip.ZipEntry" ).init( "tables/#arguments.table#.json" ) );
		writeText( arguments.zip, "[" );

		while ( true ) {
			var rows = repository.page( arguments.table, names, orderBy, arguments.idColumn, arguments.firmId, variables.PAGE_SIZE, offset );

			for ( var row in rows ) {
				writeText( arguments.zip, ( total ? "," : "" ) & chr( 10 ) & jsonRow( row, columns ) );
				total++;
			}

			if ( rows.recordCount < variables.PAGE_SIZE ) {
				break;
			}

			offset += variables.PAGE_SIZE;
		}

		writeText( arguments.zip, chr( 10 ) & "]" & chr( 10 ) );
		arguments.zip.closeEntry();

		return total;
	}

	/**
	 * A row as JSON, written by hand rather than with serializeJSON(), which
	 * on ACF turns text that looks like a number ("0412 555 000", "007")
	 * into a number. Dates are ISO text, decimals text so money keeps every
	 * digit, NULL is null. ACF reads NULL as "", so an empty value in a
	 * column that is not text is taken as NULL.
	 */
	private string function jsonRow( required struct row, required array columns ){
		var pairs = [];

		for ( var column in arguments.columns ) {
			pairs.append( jsonText( column.name ) & ":" & jsonValue( arguments.row[ column.name ], column.type ) );
		}

		return "{" & pairs.toList( "," ) & "}";
	}

	string function jsonValue( required any value, required string type ){
		var text = listFindNoCase( "char,varchar,tinytext,text,mediumtext,longtext,enum,set,json", arguments.type );

		if ( isSimpleValue( arguments.value ) && !len( arguments.value ) && !text ) {
			return "null";
		}

		if ( listFindNoCase( "datetime,timestamp", arguments.type ) ) {
			return jsonText( dateTimeFormat( arguments.value, "yyyy-mm-dd'T'HH:nn:ss" ) );
		}

		if ( arguments.type == "date" ) {
			return jsonText( dateFormat( arguments.value, "yyyy-mm-dd" ) );
		}

		if ( listFindNoCase( "tinyint,smallint,mediumint,int,bigint", arguments.type ) && isNumeric( arguments.value ) ) {
			return toString( int( arguments.value ) );
		}

		if ( isBoolean( arguments.value ) && arguments.type == "bit" ) {
			return arguments.value ? "true" : "false";
		}

		if ( listFindNoCase( "binary,varbinary,blob,tinyblob,mediumblob,longblob", arguments.type ) && isBinary( arguments.value ) ) {
			return jsonText( binaryEncode( arguments.value, "base64" ) );
		}

		return jsonText( toString( arguments.value ) );
	}

	/** A JSON string literal. */
	string function jsonText( required string text ){
		var out = replace( arguments.text, "\", "\\", "all" );

		out = replace( out, """", "\""", "all" );
		out = replace( out, chr( 13 ), "\r", "all" );
		out = replace( out, chr( 10 ), "\n", "all" );
		out = replace( out, chr( 9 ), "\t", "all" );
		// The other control characters, which JSON does not allow raw: escaped, not dropped.
		// NUL is dropped: ACF's chr( 0 ) is not a character to search for.
		out = reReplace( out, "\x00", "", "all" );

		for ( var code = 1; code <= 31; code++ ) {
			if ( code != 9 && code != 10 && code != 13 ) {
				out = replace( out, chr( code ), "\u" & right( "000" & formatBaseN( code, 16 ), 4 ), "all" );
			}
		}

		return """" & out & """";
	}

	/** @return { providerName : fileCount } */
	private struct function writeFiles( required any zip, required numeric firmId ){
		var counts    = {};
		var providers = registry.getFileProviders();

		for ( var name in providers ) {
			var provider = providers[ name ];
			var files    = provider( arguments.firmId );

			counts[ name ] = 0;

			for ( var file in files ) {
				if ( !fileExists( file.path ) ) {
					continue;
				}

				arguments.zip.putNextEntry( createObject( "java", "java.util.zip.ZipEntry" ).init( "files/#name#/#file.entry#" ) );
				createObject( "java", "java.nio.file.Files" ).copy( createObject( "java", "java.io.File" ).init( file.path ).toPath(), arguments.zip );
				arguments.zip.closeEntry();
				counts[ name ]++;
			}
		}

		return counts;
	}

	private string function readme( required numeric firmId, required struct counts, required struct files ){
		var firm  = firmRepo.findById( arguments.firmId );
		var nl    = chr( 10 );
		var text  = "Export of #firm.getName()# (#firm.getSlug()#)" & nl
			& "Made #dateTimeFormat( now(), 'yyyy-mm-dd HH:nn' )# UTC" & nl & nl
			& "tables/   one JSON file per table: an array of rows, one object per row." & nl
			& "          Dates are UTC as yyyy-mm-ddTHH:mm:ss; amounts are text, to keep every digit." & nl
			& "files/    the stored files, by module, under the storage key the tables refer to." & nl
			& "          A file that has not passed the malware scan is not included." & nl & nl
			& "Left out on purpose: password hashes, sign-in and integration token hashes," & nl
			& "two-step secrets and recovery codes, password reset links, AI provider keys." & nl & nl
			& "Tables and rows:" & nl;
		var names = structKeyArray( arguments.counts );

		names.sort( "textnocase" );

		for ( var name in names ) {
			text &= "  " & name & ": " & arguments.counts[ name ] & nl;
		}

		text &= nl & "Files:" & nl;

		for ( var provider in arguments.files ) {
			text &= "  " & provider & ": " & arguments.files[ provider ] & nl;
		}

		return text;
	}

	private struct function present( required struct row, required numeric userId ){
		var ready = arguments.row.status == "ready" && isDate( arguments.row.expires_at ) && dateCompare( arguments.row.expires_at, now() ) > 0;

		return {
			"id"          : javacast( "int", arguments.row.id ),
			"status"      : arguments.row.status,
			"requestedBy" : javacast( "int", arguments.row.requested_by ),
			"isMine"      : arguments.row.requested_by == arguments.userId,
			"canDownload" : ready && arguments.row.requested_by == arguments.userId,
			"sizeBytes"   : isNumeric( arguments.row.size_bytes ) ? arguments.row.size_bytes : 0,
			"summary"     : isJSON( arguments.row.summary ?: "" ) ? deserializeJSON( arguments.row.summary ) : {},
			"error"       : arguments.row.error ?: "",
			"createdAt"   : dateTimeFormat( arguments.row.created_at, "iso" ),
			"completedAt" : isDate( arguments.row.completed_at ?: "" ) ? dateTimeFormat( arguments.row.completed_at, "iso" ) : "",
			"expiresAt"   : isDate( arguments.row.expires_at ?: "" ) ? dateTimeFormat( arguments.row.expires_at, "iso" ) : ""
		};
	}

	private function writeEntry( required any zip, required string name, required string text ){
		arguments.zip.putNextEntry( createObject( "java", "java.util.zip.ZipEntry" ).init( arguments.name ) );
		writeText( arguments.zip, arguments.text );
		arguments.zip.closeEntry();
	}

	private function writeText( required any zip, required string text ){
		arguments.zip.write( arguments.text.getBytes( "UTF-8" ) );
	}

	/** Never under the webroot, and only ever a key this service made. */
	private string function pathOf( required string key ){
		if ( !reFind( "^firm/[0-9]+/[a-f0-9]{32}\.zip$", arguments.key ) ) {
			throw( type = "Export.InvalidKey", message = "Not an export file." );
		}

		return reReplace( expandPath( variables.ROOT ), "[/\\]+$", "" ) & "/" & arguments.key;
	}

	private function ensureDirectory( required string path ){
		if ( !directoryExists( arguments.path ) ) {
			directoryCreate( arguments.path, true, true );
		}
	}

	private string function randomHex(){
		var bytes = createObject( "java", "java.lang.reflect.Array" ).newInstance( createObject( "java", "java.lang.Byte" ).TYPE, 16 );

		createObject( "java", "java.security.SecureRandom" ).init().nextBytes( bytes );

		return lCase( binaryEncode( bytes, "hex" ) );
	}

}
