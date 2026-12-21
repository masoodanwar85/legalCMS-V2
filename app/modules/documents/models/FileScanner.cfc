/**
 * The malware check on every stored file.
 *
 * Runs the command in the `scanCommand` setting (`DOCUMENTS_SCAN_COMMAND`),
 * for example `/opt/homebrew/bin/clamdscan` (run with `--fdpass`), on the file and reads its
 * answer the way ClamAV writes it:
 *
 *     /path/to/file: OK
 *     /path/to/file: Win.Test.EICAR_HDB-1 FOUND
 *
 * With no command configured, a file is recorded `not_scanned`, and whether
 * it can be downloaded is the `allowUnscanned` setting's call (see
 * DocumentService.openFile), which is off unless the environment is
 * development. A scanner that fails to answer is `failed`, never `clean`.
 */
component singleton {

	property name="settings" inject="coldbox:moduleSettings:documents";
	property name="log"      inject="logbox:logger:{this}";

	/** @return { status : clean|infected|not_scanned|failed, detail } */
	struct function scan( required string path ){
		var command = structKeyExists( variables.settings, "scanCommand" ) ? trim( variables.settings.scanCommand ) : "";

		if ( !len( command ) ) {
			return { "status" : "not_scanned", "detail" : "No scanner is configured." };
		}

		var output   = "";
		var problems = "";

		try {
			cfexecute(
				name          = command,
				// --fdpass: clamd runs as its own user, which cannot open our
				// files; this hands it the open file instead of the path.
				arguments     = [ "--no-summary", "--fdpass", arguments.path ],
				variable      = "output",
				errorVariable = "problems",
				timeout       = 120
			);
		} catch ( any e ) {
			variables.log.error( "The malware scanner could not be run: #e.message#" );

			return { "status" : "failed", "detail" : left( "The scanner could not be run.", 255 ) };
		}

		var answer = trim( output );

		if ( reFindNoCase( "\sFOUND$", answer ) ) {
			// The signature name, without the path.
			return { "status" : "infected", "detail" : left( trim( reReplace( listLast( answer, ":" ), "\s*FOUND$", "" ) ), 255 ) };
		}

		if ( reFindNoCase( ":\s*OK$", answer ) ) {
			return { "status" : "clean", "detail" : "" };
		}

		variables.log.warn( "The malware scanner gave no verdict: #left( answer & ' ' & problems, 500 )#" );

		return { "status" : "failed", "detail" : "The scanner gave no verdict." };
	}

	/**
	 * For the health check: `ok` when the scanner passes a harmless file,
	 * `not_configured` with no command, `not_answering` otherwise. The
	 * answer is kept a minute, as the health endpoint needs no sign-in.
	 */
	string function health(){
		if ( !isConfigured() ) {
			return "not_configured";
		}

		if ( structKeyExists( variables, "lastHealth" ) && dateDiff( "s", variables.lastHealth.at, now() ) < 60 ) {
			return variables.lastHealth.status;
		}

		var probe = getTempFile( getTempDirectory(), "scan" );

		try {
			fileWrite( probe, "LegalCMS scanner check" );
			var status = scan( probe ).status == "clean" ? "ok" : "not_answering";
		} finally {
			if ( fileExists( probe ) ) {
				fileDelete( probe );
			}
		}

		variables.lastHealth = { "at" : now(), "status" : status };

		return status;
	}

	boolean function isConfigured(){
		return structKeyExists( variables.settings, "scanCommand" ) && len( trim( variables.settings.scanCommand ) ) > 0;
	}

	/** May a file with this scan status be downloaded? Infected never; clean always; the rest by setting. */
	boolean function mayServe( required string status ){
		if ( arguments.status == "clean" ) {
			return true;
		}

		if ( arguments.status == "infected" ) {
			return false;
		}

		return structKeyExists( variables.settings, "allowUnscanned" )
			&& isBoolean( variables.settings.allowUnscanned )
			&& variables.settings.allowUnscanned;
	}

}
