/**
 * A firm's AI providers: which services it uses, its key for each, the
 * model to ask, whether each is switched on, and the order they are tried.
 *
 * A key goes in and never comes out. Nothing here returns it: a record
 * carries `hasKey` and the last few characters (`keyHint`), so a person can
 * tell which key is saved without anyone being able to read it back,
 * including through the change log, which records what this returns.
 */
component singleton {

	property name="repository" inject="AiProviderRepository@ai";
	property name="catalogue"  inject="ProviderCatalogue@ai";
	property name="keyBox"     inject="AiKeyBox@ai";
	property name="urlPolicy"  inject="UrlPolicy@ai";
	// Not `http`: unscoped, ACF reads that name from the CGI scope.
	property name="sender"     inject="AiHttp@ai";
	property name="wirebox"    inject="wirebox";

	variables.MODEL_SHAPE = "^[A-Za-z0-9][A-Za-z0-9._:/@+-]*$";
	variables.MAX_ORDER   = 999;

	/** The services a firm can add, for the screen's list. */
	array function kinds(){
		return catalogue.all().map( ( definition ) => {
			return {
				"kind"      : definition.kind,
				"label"     : definition.label,
				"keyNeeded" : definition.keyNeeded,
				"ownUrl"    : definition.ownUrl,
				"baseUrl"   : definition.baseUrl
			};
		} );
	}

	array function list( required numeric firmId ){
		var out = [];

		for ( var record in repository.listForFirm( arguments.firmId ) ) {
			out.append( present( record ) );
		}

		return out;
	}

	/** @throws Ai.ProviderNotFound */
	struct function get( required numeric firmId, required numeric id ){
		var record = repository.findInFirm( arguments.firmId, arguments.id );

		if ( record.isEmpty() ) {
			throw( type = "Ai.ProviderNotFound", message = "No such AI provider." );
		}

		return present( record );
	}

	/**
	 * @input { kind, name?, model?, baseUrl?, apiKey?, isEnabled?, priority? }
	 * @throws Ai.InvalidProvider, Ai.InvalidKind, Ai.InvalidBaseUrl, Ai.UnusableKeyStore, Records.AlreadyExists
	 */
	struct function create( required numeric firmId, required struct input ){
		var kind       = textOf( arguments.input, "kind" );
		var definition = catalogue.get( kind );
		var values     = {
			"kind"      : kind,
			"name"      : len( textOf( arguments.input, "name" ) ) ? textOf( arguments.input, "name" ) : definition.label,
			"model"     : textOf( arguments.input, "model" ),
			"baseUrl"   : definition.ownUrl ? urlPolicy.check( textOf( arguments.input, "baseUrl" ) ) : "",
			"isEnabled" : flagOf( arguments.input, "isEnabled", false ),
			"priority"  : structKeyExists( arguments.input, "priority" ) ? orderOf( arguments.input.priority ) : repository.nextPriority( arguments.firmId )
		};
		var key = keyOf( arguments.input );

		refuseIfInvalid( definition, values, len( key ) > 0 );

		// Sealed before anything is written, so a server with no key store
		// refuses the whole save rather than keeping a provider with no key.
		var sealed = len( key ) ? keyBox.seal( key ) : "";
		var stored = {};

		transaction {
			stored = repository.insert( arguments.firmId, values );

			if ( len( sealed ) ) {
				repository.storeKey( arguments.firmId, stored.id, sealed, hintOf( key ) );
			}
		}

		return get( arguments.firmId, stored.id );
	}

	/**
	 * Only the fields given change. `apiKey` replaces the key; leaving it
	 * out keeps the saved one; `removeKey: true` removes it.
	 *
	 * @version The version the edit was made against.
	 * @throws Ai.ProviderNotFound, Ai.InvalidProvider, Persistence.Stale, ...
	 */
	struct function update(
		required numeric firmId,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current    = get( arguments.firmId, arguments.id );
		var definition = catalogue.get( current.kind );

		if ( structKeyExists( arguments.input, "kind" ) && textOf( arguments.input, "kind" ) != current.kind ) {
			invalid( "kind", "A provider's service cannot be changed. Add a new provider instead." );
		}

		var changes = {};

		if ( structKeyExists( arguments.input, "name" ) ) {
			changes[ "name" ] = textOf( arguments.input, "name" );
		}
		if ( structKeyExists( arguments.input, "model" ) ) {
			changes[ "model" ] = textOf( arguments.input, "model" );
		}
		if ( structKeyExists( arguments.input, "baseUrl" ) && definition.ownUrl ) {
			changes[ "baseUrl" ] = urlPolicy.check( textOf( arguments.input, "baseUrl" ) );
		}
		if ( structKeyExists( arguments.input, "isEnabled" ) ) {
			changes[ "isEnabled" ] = flagOf( arguments.input, "isEnabled", current.isEnabled );
		}
		if ( structKeyExists( arguments.input, "priority" ) ) {
			changes[ "priority" ] = orderOf( arguments.input.priority );
		}

		var key       = keyOf( arguments.input );
		var removeKey = !len( key ) && flagOf( arguments.input, "removeKey", false );

		// The saved key never follows a new address on its own: otherwise
		// anyone allowed to edit providers could point one at their own
		// server and press Test to receive a key they were never given.
		if ( structKeyExists( changes, "baseUrl" ) && changes.baseUrl != current.baseUrl && current.hasKey && !len( key ) && !removeKey ) {
			invalid( "apiKey", "Enter the API key again for the new address, or remove the saved key." );
		}
		var willHave  = len( key ) ? true : ( removeKey ? false : current.hasKey );
		var merged    = duplicate( current );

		structAppend( merged, changes, true );
		refuseIfInvalid( definition, merged, willHave );

		var sealed = len( key ) ? keyBox.seal( key ) : "";

		transaction {
			repository.updateInFirm( arguments.firmId, arguments.id, arguments.version, changes );

			if ( len( sealed ) ) {
				repository.storeKey( arguments.firmId, arguments.id, sealed, hintOf( key ) );
			} else if ( removeKey ) {
				repository.storeKey( arguments.firmId, arguments.id, "", "" );
			}
		}

		return get( arguments.firmId, arguments.id );
	}

	/** @throws Ai.ProviderNotFound */
	function remove( required numeric firmId, required numeric id ){
		get( arguments.firmId, arguments.id );
		repository.deleteInFirm( arguments.firmId, arguments.id );

		return this;
	}

	/**
	 * Check the key and the model without spending anything: list the
	 * models the key can reach, which every provider answers for free.
	 * The result is kept on the provider, for the screen.
	 *
	 * @return { status : "ok"|"failed", message, provider }
	 */
	struct function test( required numeric firmId, required numeric id ){
		var record = get( arguments.firmId, arguments.id );
		var status = "failed";
		var message = "";

		try {
			var target   = targetFor( arguments.firmId, record );
			var protocol = protocolFor( record.kind );
			var reply    = variables.sender.send( outgoing = protocol.modelsRequest( target ) );

			if ( reply.status == 200 ) {
				var models = protocol.readModels( reply.body );
				var wanted = protocol.modelId( record.model );

				if ( !len( wanted ) ) {
					status  = "ok";
					message = "Connected. Choose a model before switching it on.";
				} else if ( models.isEmpty() || models.findNoCase( wanted ) ) {
					status  = "ok";
					message = "Connected. #wanted# is available.";
				} else {
					message = "Connected, but #wanted# is not one of the #models.len()# models this key can use.";
				}
			} else {
				message = describeFailure( reply, protocol, target.apiKey );
			}
		} catch ( any e ) {
			if ( !reFind( "^Ai\.", e.type ?: "" ) ) {
				rethrow;
			}
			message = e.message;
		}

		repository.recordCheck( arguments.firmId, arguments.id, status, message );

		return { "status" : status, "message" : message, "provider" : get( arguments.firmId, arguments.id ) };
	}

	/**
	 * The models this provider's key can use, for the screen's model list.
	 *
	 * @throws Ai.ProviderFailed with the provider's own reason.
	 */
	array function listModels( required numeric firmId, required numeric id ){
		var record   = get( arguments.firmId, arguments.id );
		var target   = targetFor( arguments.firmId, record );
		var protocol = protocolFor( record.kind );
		var reply    = variables.sender.send( outgoing = protocol.modelsRequest( target ) );

		if ( reply.status != 200 ) {
			throw( type = "Ai.ProviderFailed", message = describeFailure( reply, protocol, target.apiKey ) );
		}

		return protocol.readModels( reply.body );
	}

	/* ------------------------------------------------------ for AiGateway */

	/**
	 * Everything a protocol needs to call this provider, the key opened.
	 * Never returned by the API.
	 *
	 * @throws Ai.UnusableStoredKey, Ai.InvalidBaseUrl
	 */
	struct function targetFor( required numeric firmId, required struct record ){
		var definition = catalogue.get( arguments.record.kind );
		var sealed     = repository.sealedKey( arguments.firmId, arguments.record.id );

		return {
			"baseUrl"    : definition.ownUrl ? urlPolicy.check( arguments.record.baseUrl ) : definition.baseUrl,
			"apiKey"     : len( sealed ) ? keyBox.open( sealed ) : "",
			"model"      : arguments.record.model,
			"tokenParam" : definition.tokenParam
		};
	}

	function protocolFor( required string kind ){
		switch ( catalogue.get( arguments.kind ).protocol ) {
			case "anthropic":
				return wirebox.getInstance( "AnthropicProtocol@ai" );
			case "gemini":
				return wirebox.getInstance( "GeminiProtocol@ai" );
			default:
				return wirebox.getInstance( "OpenAiProtocol@ai" );
		}
	}

	/**
	 * A failed call in words a person can act on, with the provider's own
	 * reason. The key is scrubbed out in case a provider quotes it back.
	 */
	string function describeFailure( required struct reply, required any protocol, string apiKey = "" ){
		var status = arguments.reply.status;
		var said   = status > 0 ? arguments.protocol.errorMessage( arguments.reply.body ) : "";
		var lead   = "";

		if ( status == 0 ) {
			lead = len( arguments.reply.error ) ? arguments.reply.error : "The service could not be reached.";
		} else if ( status == 401 || status == 403 ) {
			lead = "The service refused the key (#status#)";
		} else if ( status == 404 ) {
			lead = "The service does not know that address or model (#status#)";
		} else if ( status == 429 ) {
			lead = "The service is busy, or the account has run out of credit (#status#)";
		} else if ( status >= 500 ) {
			lead = "The service had a fault (#status#)";
		} else {
			lead = "The service refused the request (#status#)";
		}

		// Control characters out: the text is logged, and a server the firm
		// points at could otherwise forge log lines.
		said = trim( reReplace( said, "[\x00-\x1F\x7F]+", " ", "all" ) );

		var message = len( said ) ? reReplace( lead, "\.$", "" ) & ": " & said : lead;

		if ( len( arguments.apiKey ) >= 8 ) {
			message = replace( message, arguments.apiKey, "[key]", "all" );
		}

		return left( message, 255 );
	}

	/* ----------------------------------------------------------- internals */

	private struct function present( required struct record ){
		var out = duplicate( arguments.record );

		out[ "hasKey" ]    = len( out.keyHint ) > 0;
		out[ "kindLabel" ] = catalogue.has( out.kind ) ? catalogue.get( out.kind ).label : out.kind;

		return out;
	}

	private function refuseIfInvalid( required struct definition, required struct values, required boolean hasKey ){
		var name = arguments.values.name;

		if ( !len( name ) ) {
			invalid( "name", "Give the provider a name." );
		}
		if ( len( name ) > 100 ) {
			invalid( "name", "Keep the name to 100 characters." );
		}

		var model = arguments.values.model;

		if ( len( model ) > 150 || ( len( model ) && ( !reFind( variables.MODEL_SHAPE, model ) || find( "..", model ) ) ) ) {
			invalid( "model", "That is not a model name. Choose one from the list, or copy it from the provider's site." );
		}

		if ( arguments.values.isEnabled ) {
			if ( arguments.definition.keyNeeded && !arguments.hasKey ) {
				invalid( "apiKey", "Add the API key before switching this provider on." );
			}
			if ( !len( model ) ) {
				invalid( "model", "Choose a model before switching this provider on." );
			}
		}
	}

	/** The key given, or "". */
	private string function keyOf( required struct input ){
		var key = textOf( arguments.input, "apiKey" );

		if ( !len( key ) ) {
			return "";
		}
		if ( len( key ) < 8 || len( key ) > 1000 || reFind( "\s", key ) ) {
			invalid( "apiKey", "That does not look like an API key. Copy it again from the provider's site." );
		}

		return key;
	}

	/** Enough to recognise the key by, not enough to use it. */
	private string function hintOf( required string key ){
		return right( arguments.key, 4 );
	}

	private string function textOf( required struct input, required string field ){
		if ( !structKeyExists( arguments.input, arguments.field ) || !isSimpleValue( arguments.input[ arguments.field ] ) ) {
			return "";
		}

		return trim( toString( arguments.input[ arguments.field ] ) );
	}

	// Not elvis: `x ?: default` falls through on false.
	private boolean function flagOf( required struct input, required string field, required boolean fallback ){
		if ( !structKeyExists( arguments.input, arguments.field ) ) {
			return arguments.fallback;
		}

		var given = arguments.input[ arguments.field ];

		if ( !isSimpleValue( given ) || !isBoolean( given ) ) {
			invalid( arguments.field, "Must be true or false." );
		}

		return given ? true : false;
	}

	private numeric function orderOf( required any given ){
		if ( !isSimpleValue( arguments.given ) || !isNumeric( arguments.given ) || int( arguments.given ) != arguments.given
			|| arguments.given < 1 || arguments.given > variables.MAX_ORDER ) {
			invalid( "priority", "Use a whole number from 1 to #variables.MAX_ORDER#." );
		}

		return int( arguments.given );
	}

	private function invalid( required string field, required string message ){
		throw( type = "Ai.InvalidProvider", message = arguments.message, extendedInfo = arguments.field );
	}

}
