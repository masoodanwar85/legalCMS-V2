/**
 * OpenAI's chat completions, which OpenAI and most other providers (Mistral,
 * DeepSeek, xAI, Groq, Ollama, LM Studio) answer.
 *
 * Chat completions rather than OpenAI's newer Responses API because it is
 * the one the compatible servers copy, so one shape serves them all.
 */
component singleton extends="ai.models.protocols.BaseProtocol" {

	struct function completionRequest( required struct target, required struct prompt ){
		var messages = [];

		if ( len( arguments.prompt.system ) ) {
			messages.append( { "role" : "system", "content" : arguments.prompt.system } );
		}
		messages.append( { "role" : "user", "content" : arguments.prompt.user } );

		var body = { "model" : arguments.target.model, "messages" : messages };

		body[ arguments.target.tokenParam ] = javacast( "int", arguments.prompt.maxTokens );

		return {
			"method"  : "POST",
			"url"     : base( arguments.target ) & "/chat/completions",
			"headers" : headers( arguments.target ),
			"body"    : json.encode( body )
		};
	}

	struct function readCompletion( required string body ){
		var parsed = parse( arguments.body );
		var text   = "";
		var stop   = "";

		if ( structKeyExists( parsed, "choices" ) && isArray( parsed.choices ) && parsed.choices.len() ) {
			var choice = parsed.choices[ 1 ];

			if ( isStruct( choice ) ) {
				stop = textAt( choice, "finish_reason" );

				if ( structKeyExists( choice, "message" ) && isStruct( choice.message ) ) {
					text = textAt( choice.message, "content" );
				}
			}
		}

		var usage = structKeyExists( parsed, "usage" ) && isStruct( parsed.usage ) ? parsed.usage : {};

		return {
			"text"         : text,
			"inputTokens"  : count( usage, "prompt_tokens" ),
			"outputTokens" : count( usage, "completion_tokens" ),
			"stopReason"   : stop
		};
	}

	struct function modelsRequest( required struct target ){
		return {
			"method"  : "GET",
			"url"     : base( arguments.target ) & "/models",
			"headers" : headers( arguments.target ),
			"body"    : ""
		};
	}

	array function readModels( required string body ){
		var parsed = parse( arguments.body );
		var ids    = [];

		if ( structKeyExists( parsed, "data" ) && isArray( parsed.data ) ) {
			for ( var entry in parsed.data ) {
				if ( isStruct( entry ) ) {
					ids.append( textAt( entry, "id" ) );
				}
			}
		}

		return tidy( ids );
	}

	private struct function headers( required struct target ){
		var out = { "Content-Type" : "application/json" };

		// A local server may need no key, and some refuse an empty bearer.
		if ( len( arguments.target.apiKey ) ) {
			out[ "Authorization" ] = "Bearer " & arguments.target.apiKey;
		}

		return out;
	}

}
