/**
 * The malware scanner's verdicts, its health check, and what may be served.
 * Fake scanners in tests/resources/scanner answer the way clamdscan does;
 * nothing here needs ClamAV.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	function beforeAll(){
		super.beforeAll();
		variables.scanner  = prepareMock( getInstance( "FileScanner@documents" ) );
		variables.settings = getInstance( "coldbox:moduleSettings:documents" );
		variables.saved    = duplicate( settings );
		variables.fakes    = expandPath( "/tests/resources/scanner" );
		variables.sample   = getTempFile( getTempDirectory(), "scanspec" );
		fileWrite( sample, "just text" );
	}

	function afterAll(){
		settings.scanCommand    = saved.scanCommand;
		settings.allowUnscanned = saved.allowUnscanned;
		forgetHealth();
		if ( fileExists( sample ) ) {
			fileDelete( sample );
		}
		super.afterAll();
	}

	function run(){
		describe( "FileScanner", function(){

			beforeEach( function(){
				forgetHealth();
			} );

			it( "records not_scanned with no scanner, and reports it not configured", function(){
				settings.scanCommand = "";

				expect( scanner.scan( sample ).status ).toBe( "not_scanned" );
				expect( scanner.health() ).toBe( "not_configured" );
			} );

			it( "reads a clean answer, and reports the scanner ok", function(){
				settings.scanCommand = fakes & "/clean.sh";

				expect( scanner.scan( sample ).status ).toBe( "clean" );
				expect( scanner.health() ).toBe( "ok" );
			} );

			it( "reads a FOUND answer with its signature, and never calls that ok", function(){
				settings.scanCommand = fakes & "/found.sh";

				var result = scanner.scan( sample );

				expect( result.status ).toBe( "infected" );
				expect( result.detail ).toBe( "Win.Test.EICAR_HDB-1" );
				expect( scanner.health() ).toBe( "not_answering" );
			} );

			it( "calls a scanner that cannot run failed, never clean", function(){
				settings.scanCommand = fakes & "/no-such-scanner";

				expect( scanner.scan( sample ).status ).toBe( "failed" );
				expect( scanner.health() ).toBe( "not_answering" );
			} );

			it( "never serves an infected file, and serves unscanned ones only when allowed", function(){
				settings.allowUnscanned = false;
				expect( scanner.mayServe( "clean" ) ).toBeTrue();
				expect( scanner.mayServe( "infected" ) ).toBeFalse();
				expect( scanner.mayServe( "not_scanned" ) ).toBeFalse();
				expect( scanner.mayServe( "failed" ) ).toBeFalse();
				expect( scanner.mayServe( "pending" ) ).toBeFalse();

				settings.allowUnscanned = true;
				expect( scanner.mayServe( "not_scanned" ) ).toBeTrue();
				expect( scanner.mayServe( "infected" ) ).toBeFalse();
			} );

		} );

		describe( "GET /api/v1/health", function(){

			it( "names the scanner's state, without needing a sign-in", function(){
				settings.scanCommand = "";
				forgetHealth();

				var event = execute( route = "/api/v1/health", renderResults = true );
				var body  = deserializeJSON( event.getRenderedContent() );

				expect( body.data.checks.malwareScanner ).toBe( "not_configured" );
			} );

		} );
	}

	/** The health answer is kept a minute; make the next call ask again. */
	private function forgetHealth(){
		scanner.$property( propertyName = "lastHealth", mock = { "at" : dateAdd( "n", -5, now() ), "status" : "" } );
	}

}
