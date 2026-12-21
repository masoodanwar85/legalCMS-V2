/**
 * A firm's AI providers: only the owner (ai.providers.manage) sets them up;
 * a key goes in sealed and never comes back out, not in a response, the
 * change log or the firm export; firm B cannot see or touch firm A's; a
 * test spends nothing; and the gateway uses only enabled providers, in
 * order, moving past one that fails.
 *
 * Nothing here reaches a real provider: AiHttp is replaced with a fake that
 * answers by address.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX   = "zzt-ai-";
	variables.PASSWORD = "demo-password-123";
	variables.ONE      = "zzt-ai-one.test";
	variables.TWO      = "zzt-ai-two.test";
	variables.KEY      = "sk-zzt-0123456789abcdefWXYZ";
	variables.KEY2     = "sk-zzt-9876543210fedcbaQRST";

	function beforeAll(){
		super.beforeAll();
		variables.firms      = getInstance( "FirmService@core" );
		variables.users      = getInstance( "UserService@core" );
		variables.roles      = getInstance( "RoleService@core" );
		variables.service    = getInstance( "AiProviderService@ai" );
		variables.gateway    = getInstance( "AiGateway@ai" );
		variables.keyBox     = getInstance( "AiKeyBox@ai" );
		variables.aiSettings = getInstance( "coldbox:moduleSettings:ai" );
		variables.savedKey   = aiSettings.keyEncryptionKey;
		variables.savedEnv   = aiSettings.environment;
		variables.realHttp   = getInstance( "AiHttp@ai" );
		cleanup();

		variables.firm  = firms.createFirm( name = "AI One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "AI Two", slug = PREFIX & "two" );
		firms.addDomain( firm.getId(), ONE, true );
		firms.addDomain( other.getId(), TWO, true );
		roles.seedDefaultRolesForFirm( firm.getId() );
		roles.seedDefaultRolesForFirm( other.getId() );

		variables.owner      = makeUser( firm, "owner", "owner" );
		variables.staff      = makeUser( firm, "staff", "staff" );
		variables.otherOwner = makeUser( other, "owner", "ownerb" );

		prepareMock( service );
		prepareMock( gateway );
	}

	function afterAll(){
		aiSettings.keyEncryptionKey = savedKey;
		aiSettings.environment      = savedEnv;
		service.$property( propertyName = "sender", mock = realHttp );
		gateway.$property( propertyName = "sender", mock = realHttp );
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "AI providers", function(){

			beforeEach( function( currentSpec ){
				setup();
				aiSettings.keyEncryptionKey = toBase64( repeatString( "k", 32 ) );
				aiSettings.environment      = "development";
				queryExecute( "DELETE FROM ai_providers WHERE firm_id IN ( :a, :b )", { a : firm.getId(), b : other.getId() } );
				answers( {} );
			} );

			it( "are for ai.providers.manage only", function(){
				var made = add( { kind : "openai", apiKey : KEY, model : "gpt-zzt" } );
				var token = signIn( ONE, staff );

				expect( call( ONE, "/api/v1/ai-providers", "GET", {}, token ).status ).toBe( 403 );
				expect( call( ONE, "/api/v1/ai-providers", "POST", { kind : "anthropic", apiKey : KEY }, token ).status ).toBe( 403 );
				expect( call( ONE, "/api/v1/ai-providers/#made.id#", "PATCH", { isEnabled : true }, token ).status ).toBe( 403 );
				expect( call( ONE, "/api/v1/ai-providers/#made.id#/test", "POST", {}, token ).status ).toBe( 403 );
				expect( rowCount() ).toBe( 1 );
				expect( service.get( firm.getId(), made.id ).isEnabled ).toBeFalse();
			} );

			it( "list the services that can be added", function(){
				var listed = call( ONE, "/api/v1/ai-providers", "GET", {}, signIn( ONE, owner ) );
				var kinds  = listed.body.meta.kinds.map( ( k ) => k.kind );

				expect( listed.status ).toBe( 200 );
				expect( kinds ).toInclude( "openai" );
				expect( kinds ).toInclude( "anthropic" );
				expect( kinds ).toInclude( "gemini" );
				expect( kinds ).toInclude( "openai_compatible" );
			} );

			it( "seal the key, and never give it back", function(){
				var created = call( ONE, "/api/v1/ai-providers", "POST", { kind : "openai", name : "OpenAI main", apiKey : KEY, model : "gpt-zzt" }, signIn( ONE, owner ) );
				var stored  = queryExecute( "SELECT secret_encrypted, key_hint FROM ai_providers WHERE id = :id", { id : created.body.data.id } );
				var listed  = call( ONE, "/api/v1/ai-providers", "GET", {}, signIn( ONE, owner ) );
				var logged  = queryExecute(
					"SELECT before_json, after_json FROM api_change_log WHERE firm_id = :f AND resource_type = 'ai_provider' AND resource_id = :id",
					{ f : firm.getId(), id : created.body.data.id }
				);

				expect( created.status ).toBe( 201 );
				expect( created.body.data.hasKey ).toBeTrue();
				expect( created.body.data.keyHint ).toBe( "WXYZ" );
				expect( serializeJSON( created.body ) ).notToInclude( KEY );
				expect( serializeJSON( listed.body ) ).notToInclude( KEY );
				expect( serializeJSON( listed.body ) ).notToInclude( stored.secret_encrypted );
				expect( stored.secret_encrypted ).notToInclude( KEY );
				expect( len( stored.secret_encrypted ) ).toBeGT( 20 );
				expect( keyBox.open( stored.secret_encrypted ) ).toBe( KEY );
				expect( logged.recordCount ).toBe( 1 );
				expect( logged.after_json ).notToInclude( KEY );
				expect( logged.after_json ).notToInclude( stored.secret_encrypted );
			} );

			it( "keep the key when an edit leaves it out, replace it when one is given, and remove it on request", function(){
				var made  = add( { kind : "anthropic", apiKey : KEY, model : "claude-zzt" } );
				var token = signIn( ONE, owner );

				var renamed = call( ONE, "/api/v1/ai-providers/#made.id#", "PATCH", { name : "Claude", version : made.version }, token );
				expect( renamed.status ).toBe( 200 );
				expect( renamed.body.data.keyHint ).toBe( "WXYZ" );
				expect( keyBox.open( sealedOf( made.id ) ) ).toBe( KEY );

				var replaced = call( ONE, "/api/v1/ai-providers/#made.id#", "PATCH", { apiKey : KEY2, version : renamed.body.data.version }, token );
				expect( replaced.body.data.keyHint ).toBe( "QRST" );
				expect( keyBox.open( sealedOf( made.id ) ) ).toBe( KEY2 );

				var removed = call( ONE, "/api/v1/ai-providers/#made.id#", "PATCH", { removeKey : true, version : replaced.body.data.version }, token );
				expect( removed.body.data.hasKey ).toBeFalse();
				expect( sealedOf( made.id ) ).toBe( "" );
			} );

			it( "refuse a stale edit", function(){
				var made  = add( { kind : "anthropic", apiKey : KEY, model : "claude-zzt" } );
				var token = signIn( ONE, owner );

				call( ONE, "/api/v1/ai-providers/#made.id#", "PATCH", { name : "First", version : made.version }, token );

				var late = call( ONE, "/api/v1/ai-providers/#made.id#", "PATCH", { name : "Second", version : made.version }, token );

				expect( late.status ).toBe( 409 );
				expect( service.get( firm.getId(), made.id ).name ).toBe( "First" );
			} );

			it( "will not switch a provider on without a key or a model", function(){
				var token   = signIn( ONE, owner );
				var noKey   = call( ONE, "/api/v1/ai-providers", "POST", { kind : "anthropic", model : "claude-zzt", isEnabled : true }, token );
				var noModel = call( ONE, "/api/v1/ai-providers", "POST", { kind : "anthropic", apiKey : KEY, isEnabled : true }, token );

				expect( noKey.status ).toBe( 422 );
				expect( noKey.body.error.fieldErrors ).toHaveKey( "apiKey" );
				expect( noModel.status ).toBe( 422 );
				expect( noModel.body.error.fieldErrors ).toHaveKey( "model" );
				expect( rowCount() ).toBe( 0 );

				// Saved switched off, then switched on once it has both.
				var made = add( { kind : "anthropic", apiKey : KEY } );
				expect( made.isEnabled ).toBeFalse();
				var on = call( ONE, "/api/v1/ai-providers/#made.id#", "PATCH", { model : "claude-zzt", isEnabled : true }, token );
				expect( on.status ).toBe( 200 );
				expect( on.body.data.isEnabled ).toBeTrue();
			} );

			it( "refuse a key when the server has nothing to seal it with, and save nothing", function(){
				aiSettings.keyEncryptionKey = "";

				var refused = call( ONE, "/api/v1/ai-providers", "POST", { kind : "openai", apiKey : KEY, model : "gpt-zzt" }, signIn( ONE, owner ) );

				expect( refused.status ).toBe( 422 );
				expect( refused.body.error.message ).toInclude( "AI_KEY_ENCRYPTION_KEY" );
				expect( rowCount() ).toBe( 0 );
			} );

			it( "take an address only for an OpenAI-compatible service, and refuse an unsafe one", function(){
				var token = signIn( ONE, owner );

				var named = add( { kind : "openai", apiKey : KEY, model : "gpt-zzt", baseUrl : "https://elsewhere.example/v1" } );
				expect( named.baseUrl ).toBe( "" );

				var localServer = add( { kind : "openai_compatible", name : "Local", model : "llama", baseUrl : "http://localhost:11434/v1/" } );
				expect( localServer.baseUrl ).toBe( "http://localhost:11434/v1" );

				var withUser = call( ONE, "/api/v1/ai-providers", "POST", { kind : "openai_compatible", name : "U", baseUrl : "https://me:pw@api.example.com/v1" }, token );
				expect( withUser.status ).toBe( 422 );
				expect( withUser.body.error.fieldErrors ).toHaveKey( "baseUrl" );

				var withQuery = call( ONE, "/api/v1/ai-providers", "POST", { kind : "openai_compatible", name : "Q", baseUrl : "https://api.example.com/v1?key=x" }, token );
				expect( withQuery.status ).toBe( 422 );

				var missing = call( ONE, "/api/v1/ai-providers", "POST", { kind : "openai_compatible", name : "M" }, token );
				expect( missing.status ).toBe( 422 );

				aiSettings.environment = "production";
				for ( var unsafe in [ "http://api.example.com/v1", "https://localhost/v1", "https://127.0.0.1/v1", "https://10.1.2.3/v1", "https://[::1]/v1", "https://box.internal/v1", "https://100.100.100.200/v1", "https://198.18.0.1/v1", "https://8.8.8.8:22/v1" ] ) {
					var tried = call( ONE, "/api/v1/ai-providers", "POST", { kind : "openai_compatible", name : "P", baseUrl : unsafe }, token );
					expect( tried.status ).toBe( 422, unsafe );
				}

				// And one saved in development is refused at the call, not used.
				expect( function(){
					service.targetFor( firm.getId(), service.get( firm.getId(), localServer.id ) );
				} ).toThrow( "Ai.InvalidBaseUrl" );
				expect( rowCount() ).toBe( 2 );
			} );

			it( "will not send a saved key to a new address unless it is entered again", function(){
				var made  = add( { kind : "openai_compatible", name : "Hosted", apiKey : KEY, model : "m", baseUrl : "https://api.example.com/v1" } );
				var token = signIn( ONE, owner );

				var moved = call( ONE, "/api/v1/ai-providers/#made.id#", "PATCH", { baseUrl : "https://elsewhere.example.com/v1", version : made.version }, token );

				expect( moved.status ).toBe( 422 );
				expect( moved.body.error.fieldErrors ).toHaveKey( "apiKey" );
				expect( service.get( firm.getId(), made.id ).baseUrl ).toBe( "https://api.example.com/v1" );

				// With the key typed in again, the move is the person's own decision.
				var rekeyed = call( ONE, "/api/v1/ai-providers/#made.id#", "PATCH", { baseUrl : "https://elsewhere.example.com/v1", apiKey : KEY2, version : made.version }, token );
				expect( rekeyed.status ).toBe( 200 );
				expect( rekeyed.body.data.keyHint ).toBe( "QRST" );

				// Removing the key while moving is allowed too.
				var cleared = call( ONE, "/api/v1/ai-providers/#made.id#", "PATCH", { baseUrl : "https://third.example.com/v1", removeKey : true, version : rekeyed.body.data.version }, token );
				expect( cleared.status ).toBe( 200 );
				expect( cleared.body.data.hasKey ).toBeFalse();
			} );

			it( "refuse a service that does not exist, and changing a provider's service", function(){
				var token = signIn( ONE, owner );
				var made  = add( { kind : "openai", apiKey : KEY } );

				expect( call( ONE, "/api/v1/ai-providers", "POST", { kind : "skynet" }, token ).status ).toBe( 422 );
				expect( call( ONE, "/api/v1/ai-providers/#made.id#", "PATCH", { kind : "anthropic" }, token ).status ).toBe( 422 );
				expect( service.get( firm.getId(), made.id ).kind ).toBe( "openai" );
			} );

			it( "cannot be seen or changed by another firm", function(){
				var made  = add( { kind : "openai", apiKey : KEY, model : "gpt-zzt" } );
				var token = signIn( TWO, otherOwner );

				answers( { "api.openai.com" : { status : 200, body : '{"data":[{"id":"gpt-zzt"}]}' } } );

				expect( call( TWO, "/api/v1/ai-providers/#made.id#", "GET", {}, token ).status ).toBe( 404 );
				expect( call( TWO, "/api/v1/ai-providers/#made.id#", "PATCH", { isEnabled : true, name : "Taken" }, token ).status ).toBe( 404 );
				expect( call( TWO, "/api/v1/ai-providers/#made.id#/test", "POST", {}, token ).status ).toBe( 404 );
				expect( call( TWO, "/api/v1/ai-providers/#made.id#/models", "POST", {}, token ).status ).toBe( 404 );
				expect( call( TWO, "/api/v1/ai-providers/#made.id#", "DELETE", {}, token ).status ).toBe( 404 );
				expect( call( TWO, "/api/v1/ai-providers", "GET", {}, token ).body.data ).toHaveLength( 0 );
				expect( sent() ).toHaveLength( 0 );

				var still = service.get( firm.getId(), made.id );
				expect( still.name ).toBe( made.name );
				expect( still.isEnabled ).toBeFalse();
				expect( still.lastCheckStatus ).toBe( "" );
			} );

			it( "are tested by listing models, which spends nothing, and keep the result", function(){
				var made  = add( { kind : "openai", apiKey : KEY, model : "gpt-zzt" } );
				var token = signIn( ONE, owner );

				answers( { "api.openai.com" : { status : 200, body : '{"data":[{"id":"gpt-zzt"},{"id":"gpt-other"}]}' } } );
				var passed = call( ONE, "/api/v1/ai-providers/#made.id#/test", "POST", {}, token );

				expect( passed.status ).toBe( 200 );
				expect( passed.body.data.status ).toBe( "ok" );
				expect( passed.body.data.provider.lastCheckStatus ).toBe( "ok" );
				expect( sent() ).toHaveLength( 1 );
				expect( sent()[ 1 ].method ).toBe( "GET" );
				expect( sent()[ 1 ].url ).toBe( "https://api.openai.com/v1/models" );
				expect( sent()[ 1 ].headers.Authorization ).toBe( "Bearer " & KEY );

				// A provider that quotes the key back does not get it shown.
				answers( { "api.openai.com" : { status : 401, body : '{"error":{"message":"Incorrect API key provided: #KEY#"}}' } } );
				var failed = call( ONE, "/api/v1/ai-providers/#made.id#/test", "POST", {}, token );

				expect( failed.body.data.status ).toBe( "failed" );
				expect( failed.body.data.message ).toInclude( "refused the key" );
				expect( failed.body.data.message ).toInclude( "Incorrect API key" );
				expect( serializeJSON( failed.body ) ).notToInclude( KEY );
				expect( service.get( firm.getId(), made.id ).lastCheckStatus ).toBe( "failed" );

				answers( { "api.openai.com" : { status : 200, body : '{"data":[{"id":"gpt-other"}]}' } } );
				expect( call( ONE, "/api/v1/ai-providers/#made.id#/test", "POST", {}, token ).body.data.status ).toBe( "failed" );
			} );

			it( "list the models a key can use, and pass on the provider's refusal", function(){
				var made  = add( { kind : "gemini", apiKey : KEY } );
				var token = signIn( ONE, owner );

				answers( { "generativelanguage.googleapis.com" : { status : 200, body : '{"models":[{"name":"models/gemini-zzt","supportedGenerationMethods":["generateContent"]}]}' } } );
				var listed = call( ONE, "/api/v1/ai-providers/#made.id#/models", "POST", {}, token );

				expect( listed.status ).toBe( 200 );
				expect( listed.body.data ).toBe( [ "gemini-zzt" ] );
				expect( sent()[ 1 ].headers[ "x-goog-api-key" ] ).toBe( KEY );
				expect( sent()[ 1 ].url ).notToInclude( KEY );

				answers( { "generativelanguage.googleapis.com" : { status : 403, body : '{"error":{"message":"API key not valid."}}' } } );
				var refused = call( ONE, "/api/v1/ai-providers/#made.id#/models", "POST", {}, token );

				expect( refused.status ).toBe( 502 );
				expect( refused.body.error.message ).toInclude( "API key not valid" );
			} );

			it( "can be removed", function(){
				var made = add( { kind : "openai", apiKey : KEY } );

				expect( call( ONE, "/api/v1/ai-providers/#made.id#", "DELETE", {}, signIn( ONE, owner ) ).status ).toBe( 204 );
				expect( rowCount() ).toBe( 0 );
			} );

			it( "keep the key column out of the firm export", function(){
				var shape = prepareMock( getInstance( "FirmExportService@core" ) ).$getProperty( "SKIP_COLUMN_SHAPE" );

				expect( reFindNoCase( shape, "secret_encrypted" ) ).toBeGT( 0 );
				expect( reFindNoCase( shape, "key_hint" ) ).toBe( 0 );
			} );

		} );

		describe( "The gateway", function(){

			beforeEach( function( currentSpec ){
				setup();
				aiSettings.keyEncryptionKey = toBase64( repeatString( "k", 32 ) );
				aiSettings.environment      = "development";
				queryExecute( "DELETE FROM ai_providers WHERE firm_id IN ( :a, :b )", { a : firm.getId(), b : other.getId() } );
				answers( {} );
			} );

			it( "uses only enabled providers, in order, and moves past one that fails", function(){
				add( { kind : "gemini", name : "Off", apiKey : KEY, model : "gemini-zzt", priority : 1, isEnabled : false } );
				add( { kind : "anthropic", name : "First", apiKey : KEY, model : "claude-zzt", priority : 2, isEnabled : true } );
				add( { kind : "openai", name : "Second", apiKey : KEY2, model : "gpt-zzt", priority : 3, isEnabled : true } );
				add( { kind : "mistral", name : "Third", apiKey : KEY2, model : "mistral-zzt", priority : 4, isEnabled : true } );

				answers( {
					"api.anthropic.com" : { status : 529, body : '{"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}' },
					"api.openai.com"    : { status : 200, body : '{"choices":[{"message":{"content":"Draft"},"finish_reason":"stop"}],"usage":{"prompt_tokens":10,"completion_tokens":1}}' }
				} );

				var answer = gateway.complete( firm.getId(), { user : "Summarise", system : "Be brief." } );

				expect( answer.text ).toBe( "Draft" );
				expect( answer.providerName ).toBe( "Second" );
				expect( answer.outputTokens ).toBe( 1 );
				expect( answer.passedOver ).toHaveLength( 1 );
				expect( answer.passedOver[ 1 ].providerName ).toBe( "First" );
				expect( answer.passedOver[ 1 ].reason ).toInclude( "Overloaded" );

				var urls = sent().map( ( s ) => s.url );
				expect( urls ).toBe( [ "https://api.anthropic.com/v1/messages", "https://api.openai.com/v1/chat/completions" ] );
				expect( sent()[ 2 ].headers.Authorization ).toBe( "Bearer " & KEY2 );
			} );

			it( "passes over a provider that answers with nothing", function(){
				add( { kind : "anthropic", name : "First", apiKey : KEY, model : "claude-zzt", priority : 1, isEnabled : true } );
				add( { kind : "openai", name : "Second", apiKey : KEY, model : "gpt-zzt", priority : 2, isEnabled : true } );

				answers( {
					"api.anthropic.com" : { status : 200, body : '{"content":[],"stop_reason":"refusal"}' },
					"api.openai.com"    : { status : 200, body : '{"choices":[{"message":{"content":"Draft"}}]}' }
				} );

				var answer = gateway.complete( firm.getId(), { user : "Summarise" } );

				expect( answer.providerName ).toBe( "Second" );
				expect( answer.passedOver[ 1 ].reason ).toInclude( "refusal" );
			} );

			it( "says so when nothing is switched on, or nothing answers", function(){
				add( { kind : "openai", name : "Off", apiKey : KEY, model : "gpt-zzt", isEnabled : false } );

				expect( gateway.isAvailable( firm.getId() ) ).toBeFalse();
				expect( function(){ gateway.complete( firm.getId(), { user : "Summarise" } ); } ).toThrow( "Ai.NotConfigured" );
				expect( sent() ).toHaveLength( 0 );

				add( { kind : "anthropic", name : "On", apiKey : KEY, model : "claude-zzt", isEnabled : true } );
				answers( { "api.anthropic.com" : { status : 0, body : "", error : "The service could not be reached." } } );

				expect( gateway.isAvailable( firm.getId() ) ).toBeTrue();
				expect( function(){ gateway.complete( firm.getId(), { user : "Summarise" } ); } ).toThrow( "Ai.Unavailable" );
			} );

			it( "never uses another firm's providers", function(){
				add( { kind : "openai", name : "A's", apiKey : KEY, model : "gpt-zzt", isEnabled : true } );

				expect( function(){ gateway.complete( other.getId(), { user : "Summarise" } ); } ).toThrow( "Ai.NotConfigured" );
				expect( sent() ).toHaveLength( 0 );
			} );

		} );
	}

	/* ------------------------------------------------------------- helpers */

	/**
	 * Replace AiHttp with a fake that answers by host: `{ host : { status, body } }`.
	 * Anything else answers as if the service were unreachable. What was sent
	 * is kept for `sent()`.
	 */
	private function answers( required struct byHost ){
		// A struct holding the array: an array is copied when assigned, so a
		// closure appending to one would append to its own copy.
		variables.traffic = { "sent" : [] };

		var replies = arguments.byHost;
		var box     = variables.traffic;
		var fake    = createStub().$( "send" );

		fake.$callback( function( outgoing ){
			box.sent.append( duplicate( arguments.outgoing ) );

			for ( var host in replies ) {
				if ( find( "://" & host & "/", arguments.outgoing.url ) ) {
					var reply = replies[ host ];

					return {
						"status" : reply.status,
						"body"   : reply.body,
						"error"  : structKeyExists( reply, "error" ) ? reply.error : ""
					};
				}
			}

			return { "status" : 0, "body" : "", "error" : "The service could not be reached." };
		} );

		service.$property( propertyName = "sender", mock = fake );
		gateway.$property( propertyName = "sender", mock = fake );
	}

	private array function sent(){
		return variables.traffic.sent;
	}

	private struct function add( required struct input ){
		return service.create( firm.getId(), arguments.input );
	}

	private string function sealedOf( required numeric id ){
		var row = queryExecute( "SELECT secret_encrypted FROM ai_providers WHERE id = :id", { id : arguments.id } );

		return row.secret_encrypted ?: "";
	}

	private numeric function rowCount(){
		return queryExecute( "SELECT COUNT(*) AS n FROM ai_providers WHERE firm_id = :f", { f : firm.getId() } ).n;
	}

	private function makeUser( required any inFirm, required string roleSlug, required string name ){
		var host = arguments.inFirm.getId() == firm.getId() ? ONE : TWO;
		var user = users.createUser( arguments.inFirm.getId(), arguments.name, "#arguments.name#@#host#", PASSWORD );

		users.assignRole( user.getId(), roles.getRoleBySlugForFirm( arguments.roleSlug, arguments.inFirm.getId() ).getId() );

		return user;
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
