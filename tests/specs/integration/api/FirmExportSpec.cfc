/**
 * Exporting a firm's data: firm A's export holds none of firm B's rows or
 * files, and no credentials; only the person who asked can download it; and
 * the file is deleted when its time is up.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX   = "zzt-export-";
	variables.PASSWORD = "demo-password-123";
	variables.ONE      = "zzt-export-one.test";
	variables.TWO      = "zzt-export-two.test";

	function beforeAll(){
		super.beforeAll();
		variables.firms    = getInstance( "FirmService@core" );
		variables.users    = getInstance( "UserService@core" );
		variables.roles    = getInstance( "RoleService@core" );
		variables.tokens   = getInstance( "ApiTokenService@core" );
		variables.exports  = getInstance( "FirmExportService@core" );
		variables.repo     = getInstance( "FirmExportRepository@core" );
		variables.settings = getInstance( "coldbox:moduleSettings:core" );
		variables.savedKey = structKeyExists( settings, "twoStepKey" ) ? settings.twoStepKey : "";
		cleanup();

		variables.firm  = firms.createFirm( name = "Export One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Export Two", slug = PREFIX & "two" );
		firms.addDomain( firm.getId(), ONE, true );
		firms.addDomain( other.getId(), TWO, true );
		roles.seedDefaultRolesForFirm( firm.getId() );
		roles.seedDefaultRolesForFirm( other.getId() );

		variables.owner       = makeUser( firm, "owner", "owner" );
		variables.secondOwner = makeUser( firm, "owner", "owner2" );
		variables.staff       = makeUser( firm, "staff", "staff" );
		variables.otherOwner  = makeUser( other, "owner", "ownerb" );

		// Data that must travel, and data that must not cross over.
		firms.setSetting( firm.getId(), "zzt.phone", "0412 555 000" );
		firms.setSetting( firm.getId(), "zzt.marker", "firm-a-only" );
		firms.setSetting( other.getId(), "zzt.marker", "firm-b-only" );

		// Credentials of firm A's people, none of which may be exported.
		variables.integration = tokens.issue( firmId = firm.getId(), userId = owner.getId(), name = "Integration" );
		settings.twoStepKey = toBase64( repeatString( "e", 32 ) );
		getInstance( "TwoStepRepository@core" ).savePendingSecret( owner.getId(), getInstance( "SecretBox@core" ).seal( "SECRETSECRET" ) );

		// A stored document file for each firm.
		variables.fileA = storeFile( firm.getId(), "firm a document", "clean" );
		variables.fileB = storeFile( other.getId(), "firm b document", "clean" );
		// Firm A's own, but it failed the scan: an export must not hand it out.
		variables.fileBad = storeFile( firm.getId(), "firm a infected document", "infected" );

		// One export of firm A, built in the foreground, for the first suite.
		var exportId = repo.create( firm.getId(), owner.getId() );

		exports.build( exportId, firm.getId() );

		variables.built   = repo.findForFirm( firm.getId(), exportId );
		variables.entries = readZip( exports.fileFor( firm.getId(), owner.getId(), exportId ).path );

		var texts = [];
		for ( var name in entries ) {
			texts.append( entries[ name ] );
		}
		variables.allText = texts.toList( chr( 10 ) );
	}

	function afterAll(){
		settings.twoStepKey = savedKey;
		for ( var path in [ fileA.path, fileB.path, fileBad.path ] ) {
			if ( fileExists( path ) ) {
				fileDelete( path );
			}
		}
		// The ZIPs this spec made; the rows go with the firms.
		for ( var id in [ firm.getId(), other.getId() ] ) {
			var folder = expandPath( "/storage/exports" ) & "/firm/" & id;
			if ( directoryExists( folder ) ) {
				directoryDelete( folder, true );
			}
		}
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "What an export holds", function(){


			it( "is ready, with a README listing the tables", function(){
				expect( built.status ).toBe( "ready" );
				expect( entries ).toHaveKey( "README.txt" );
				expect( entries[ "README.txt" ] ).toInclude( "firm_settings:" );
				expect( entries ).toHaveKey( "tables/firms.json" );
				expect( entries ).toHaveKey( "tables/users.json" );
				expect( entries ).toHaveKey( "tables/firm_settings.json" );
			} );

			it( "holds only firm A's rows, in every table", function(){
				var firmRows = deserializeJSON( entries[ "tables/firms.json" ] );

				expect( firmRows ).toHaveLength( 1 );
				expect( firmRows[ 1 ].id ).toBe( firm.getId() );

				for ( var name in entries ) {
					if ( !reFind( "^tables/.+\.json$", name ) || name == "tables/firms.json" ) {
						continue;
					}
					for ( var row in deserializeJSON( entries[ name ] ) ) {
						expect( row.firm_id ).toBe( firm.getId(), "#name# holds a row of firm #row.firm_id#" );
					}
				}

				expect( allText ).toInclude( "firm-a-only" );
				expect( allText ).notToInclude( "firm-b-only" );
				expect( allText ).notToInclude( otherOwner.getEmail() );
			} );

			it( "keeps text that looks like a number as text", function(){
				expect( entries[ "tables/firm_settings.json" ] ).toInclude( """0412 555 000""" );
				// Control characters are escaped, so the copy is complete.
				expect( exports.jsonText( "a" & chr( 1 ) & "b" & chr( 31 ) ) ).toBe( """a\u0001b\u001f""" );
			} );

			it( "holds firm A's stored files and not firm B's", function(){
				expect( entries ).toHaveKey( "files/documents/#fileA.key#" );
				expect( trim( entries[ "files/documents/#fileA.key#" ] ) ).toBe( trim( fileRead( fileA.path ) ) );
				expect( entries ).notToHaveKey( "files/documents/#fileB.key#" );
				expect( allText ).notToInclude( "firm b document" );
			} );

			it( "leaves out a file that failed the malware scan", function(){
				expect( entries ).notToHaveKey( "files/documents/#fileBad.key#" );
				expect( allText ).notToInclude( "firm a infected document" );
				expect( entries[ "README.txt" ] ).toInclude( "has not passed the malware scan is not included" );
			} );

			it( "leaves out every credential", function(){
				var user = queryExecute( "SELECT password_hash FROM users WHERE id = :id", { id : owner.getId() } );
				var two  = queryExecute( "SELECT secret_encrypted FROM user_two_step WHERE user_id = :id", { id : owner.getId() } );

				expect( allText ).notToInclude( "password_hash" );
				expect( allText ).notToInclude( user.password_hash );
				expect( allText ).notToInclude( "token_hash" );
				expect( allText ).notToInclude( integration.getTokenHash() );
				expect( allText ).notToInclude( two.secret_encrypted );
				expect( entries ).notToHaveKey( "tables/auth_challenges.json" );
				expect( entries ).notToHaveKey( "tables/password_resets.json" );
				expect( entries ).notToHaveKey( "tables/user_two_step.json" );
				expect( entries ).notToHaveKey( "tables/user_recovery_codes.json" );
			} );

		} );

		describe( "The export API", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			it( "is for firm.export only", function(){
				var before = repo.listForFirm( firm.getId() ).len();

				expect( call( ONE, "/api/v1/firm-exports", "POST", {}, signIn( ONE, staff ) ).status ).toBe( 403 );
				expect( call( ONE, "/api/v1/firm-exports", "GET", {}, signIn( ONE, staff ) ).status ).toBe( 403 );
				expect( repo.listForFirm( firm.getId() ).len() ).toBe( before );
			} );

			it( "builds in the background, logs who asked, and lets only them download it", function(){
				var started = call( ONE, "/api/v1/firm-exports", "POST", {}, signIn( ONE, owner ) );

				expect( started.status ).toBe( 202 );

				var id    = started.body.data.id;
				var found = waitFor( firm.getId(), id );

				expect( found.status ).toBe( "ready" );
				expect(
					queryExecute(
						"SELECT user_id FROM api_change_log WHERE firm_id = :f AND resource_type = 'firm_export' AND resource_id = :id AND action = 'create'",
						{ f : firm.getId(), id : id }
					).user_id
				).toBe( owner.getId() );

				var mine = download( ONE, id, signIn( ONE, owner ) );
				expect( mine.status ).toBe( 200 );

				var theirs = download( ONE, id, signIn( ONE, secondOwner ) );
				expect( theirs.status ).toBe( 404 );

				var listed = call( ONE, "/api/v1/firm-exports", "GET", {}, signIn( ONE, secondOwner ) ).body.data;
				expect( listed[ 1 ].canDownload ).toBeFalse();
			} );

			it( "refuses a second export while one is being made", function(){
				var pending = repo.create( firm.getId(), owner.getId() );

				try {
					var result = call( ONE, "/api/v1/firm-exports", "POST", {}, signIn( ONE, owner ) );
				} finally {
					repo.setStatus( firm.getId(), pending, "failed" );
				}

				expect( result.status ).toBe( 409 );
			} );

			it( "will not show or hand over firm A's export to firm B", function(){
				var exportId = repo.create( firm.getId(), owner.getId() );
				exports.build( exportId, firm.getId() );

				var otherToken = signIn( TWO, otherOwner );

				expect( call( TWO, "/api/v1/firm-exports/#exportId#", "GET", {}, otherToken ).status ).toBe( 404 );
				expect( download( TWO, exportId, otherToken ).status ).toBe( 404 );
				expect( call( TWO, "/api/v1/firm-exports", "GET", {}, otherToken ).body.data.filter( ( e ) => e.id == exportId ) ).toBeEmpty();
			} );

			it( "is refused to someone an ethical wall shuts out of a matter, before and after it is made", function(){
				var exportId = repo.create( firm.getId(), owner.getId() );
				exports.build( exportId, firm.getId() );

				var matterId = wallOut( owner.getId() );

				try {
					var before = repo.listForFirm( firm.getId() ).len();
					var start  = call( ONE, "/api/v1/firm-exports", "POST", {}, signIn( ONE, owner ) );
					var fetch  = download( ONE, exportId, signIn( ONE, owner ) );
					var after  = repo.listForFirm( firm.getId() ).len();
					// Someone the wall does not touch is unaffected.
					var other  = call( ONE, "/api/v1/firm-exports", "POST", {}, signIn( ONE, secondOwner ) );
				} finally {
					queryExecute( "DELETE FROM matters WHERE id = :id", { id : matterId } );
				}

				expect( start.status ).toBe( 422 );
				expect( start.body.error.message ).toInclude( "ethical wall" );
				expect( after ).toBe( before );
				expect( fetch.status ).toBe( 422 );
				expect( other.status ).toBe( 202 );
				waitFor( firm.getId(), other.body.data.id );
			} );

			it( "lets a new export start when an earlier one died mid-build", function(){
				var dead = repo.create( firm.getId(), owner.getId() );

				queryExecute(
					"UPDATE firm_exports SET status = 'running', updated_at = :t WHERE id = :id",
					{ t : { value : dateAdd( "h", -3, now() ), cfsqltype : "cf_sql_timestamp" }, id : dead }
				);

				var started = call( ONE, "/api/v1/firm-exports", "POST", {}, signIn( ONE, owner ) );

				expect( started.status ).toBe( 202 );
				waitFor( firm.getId(), started.body.data.id );

				exports.purgeExpired();
				expect( repo.findForFirm( firm.getId(), dead ).status ).toBe( "failed" );
			} );

			it( "deletes the file when its time is up and keeps the record", function(){
				var exportId = repo.create( firm.getId(), owner.getId() );
				exports.build( exportId, firm.getId() );
				var path = exports.fileFor( firm.getId(), owner.getId(), exportId ).path;

				queryExecute(
					"UPDATE firm_exports SET expires_at = :t WHERE id = :id",
					{ t : { value : dateAdd( "n", -1, now() ), cfsqltype : "cf_sql_timestamp" }, id : exportId }
				);

				expect( exports.purgeExpired() ).toBeGTE( 1 );
				expect( fileExists( path ) ).toBeFalse();
				expect( repo.findForFirm( firm.getId(), exportId ).status ).toBe( "expired" );
				expect( download( ONE, exportId, signIn( ONE, owner ) ).status ).toBe( 404 );
			} );

		} );
	}

	/* ---------------------------------------------------------------------- */

	/** A matter of firm A with a `deny` wall on this user. @return the matter id. */
	private numeric function wallOut( required numeric userId ){
		queryExecute(
			"INSERT INTO matters ( firm_id, matter_number, title, opened_on, created_at, updated_at )
			 VALUES ( :f, :n, 'Walled matter', CURDATE(), NOW(), NOW() )",
			{ f : firm.getId(), n : "ZZT-" & left( createUUID(), 8 ) },
			{ result : "made" }
		);

		queryExecute(
			"INSERT INTO matter_access ( firm_id, matter_id, user_id, access, recorded_by_name, created_at )
			 VALUES ( :f, :m, :u, 'deny', 'Spec', NOW() )",
			{ f : firm.getId(), m : made.generatedKey, u : arguments.userId }
		);

		return made.generatedKey;
	}

	private function makeUser( required any inFirm, required string roleSlug, required string name ){
		var host = arguments.inFirm.getId() == firm.getId() ? ONE : TWO;
		var user = users.createUser( arguments.inFirm.getId(), arguments.name, "#arguments.name#@#host#", PASSWORD );

		users.assignRole( user.getId(), roles.getRoleBySlugForFirm( arguments.roleSlug, arguments.inFirm.getId() ).getId() );

		return user;
	}

	private struct function storeFile( required numeric firmId, required string content, required string scanStatus ){
		var key  = "firm/#arguments.firmId#/2026/12/#lCase( replace( createUUID(), '-', '', 'all' ) )#.txt";
		var path = expandPath( "/storage/documents" ) & "/" & key;

		if ( !directoryExists( getDirectoryFromPath( path ) ) ) {
			directoryCreate( getDirectoryFromPath( path ), true, true );
		}
		fileWrite( path, arguments.content );

		getInstance( "StoredFileRepository@documents" ).insert( arguments.firmId, {
			"storageKey" : key,
			"sha256"     : lCase( hash( arguments.content, "SHA-256" ) ),
			"sizeBytes"  : len( arguments.content ),
			"mimeType"   : "text/plain",
			"extension"  : "txt",
			"scanStatus" : arguments.scanStatus
		} );

		return { "key" : key, "path" : path };
	}

	/** name -> text of every entry in a ZIP. */
	private struct function readZip( required string path ){
		var zip     = createObject( "java", "java.util.zip.ZipFile" ).init( arguments.path );
		var out     = {};
		var entries = zip.entries();

		try {
			while ( entries.hasMoreElements() ) {
				var entry = entries.nextElement();
				var bytes = zip.getInputStream( entry ).readAllBytes();

				out[ entry.getName() ] = createObject( "java", "java.lang.String" ).init( bytes, "UTF-8" );
			}
		} finally {
			zip.close();
		}

		return out;
	}

	private struct function waitFor( required numeric firmId, required numeric id ){
		for ( var i = 1; i <= 60; i++ ) {
			var row = repo.findForFirm( arguments.firmId, arguments.id );

			if ( listFind( "ready,failed", row.status ) ) {
				return row;
			}
			sleep( 500 );
		}

		return repo.findForFirm( arguments.firmId, arguments.id );
	}

	/** Over real HTTP: the file is streamed with cfcontent, which a test request cannot hold. */
	private struct function download( required string host, required numeric id, required string token ){
		var response = {};

		cfhttp( url = "http://127.0.0.1:" & cgi.server_port & "/api/v1/firm-export-files/#arguments.id#", method = "get", result = "response", timeout = 60, getAsBinary = "yes" ) {
			cfhttpparam( type = "header", name = "Host", value = arguments.host );
			cfhttpparam( type = "header", name = "Authorization", value = "Bearer " & arguments.token );
		}

		return { "status" : val( response.statusCode ) };
	}

	private string function signIn( required string host, required any user ){
		return call( arguments.host, "/api/v1/auth/login", "POST", { email : arguments.user.getEmail(), password : PASSWORD } ).body.data.token;
	}

	private struct function call(
		required string host,
		required string uri,
		string method = "GET",
		struct params = {},
		string token  = ""
	){
		setup();

		var headers = { "Host" : arguments.host };

		if ( len( arguments.token ) ) {
			headers[ "Authorization" ] = "Bearer " & arguments.token;
		}

		var event = this.request( route = arguments.uri, params = arguments.params, headers = headers, method = arguments.method );
		var body  = event.getRenderedContent();

		return {
			"status" : event.getStatusCode(),
			"body"   : isJSON( body ) ? deserializeJSON( body ) : {}
		};
	}

	private function cleanup(){
		queryExecute( "DELETE FROM firms WHERE slug LIKE :p", { p : PREFIX & "%" } );
	}

}
