/**
 * Anthropic's Messages API, for Claude.
 *
 * Sends API version 2026-10-21, on which `temperature`, `top_p` and `top_k`
 * are refused, so none is sent. A reply that stops for `refusal` is read
 * back with its stop reason and no text; the gateway moves on from it.
 */
component singleton extends="ai.models.protocols.BaseProtocol" {

	variables.API_VERSION = "2026-10-21";

	struct function completionRequest( required struct target, required struct prompt ){
		var body = {
			"model"      : arguments.target.model,
			"max_tokens" : javacast( "int", arguments.prompt.maxTokens )
		};

		if ( len( arguments.prompt.system ) ) {
			body[ "system" ] = arguments.prompt.system;
		}
		body[ "messages" ] = [ { "role" : "user", "content" : arguments.prompt.user } ];

		return {
			"method"  : "POST",
			"url"     : base( arguments.target ) & "/messages",
			"headers" : headers( arguments.target ),
			"body"    : json.encode( body )
		};
	}

	struct function readCompletion( required string body ){
		var parsed = parse( arguments.body );
		var parts  = [];

		if ( structKeyExists( parsed, "content" ) && isArray( parsed.content ) ) {
			for ( var block in parsed.content ) {
				// Only text: thinking blocks are the model's working, not its answer.
				if ( isStruct( block ) && textAt( block, "type" ) == "text" ) {
					parts.append( textAt( block, "text" ) );
				}
			}
		}

		var usage = structKeyExists( parsed, "usage" ) && isStruct( parsed.usage ) ? parsed.usage : {};

		return {
			"text"         : parts.toList( "" ),
			"inputTokens"  : count( usage, "input_tokens" ),
			"outputTokens" : count( usage, "output_tokens" ),
			"stopReason"   : textAt( parsed, "stop_reason" )
		};
	}

	struct function modelsRequest( required struct target ){
		return {
			"method"  : "GET",
			"url"     : base( arguments.target ) & "/models?limit=1000",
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
		return {
			"Content-Type"      : "application/json",
			"x-api-key"         : arguments.target.apiKey,
			"anthropic-version" : variables.API_VERSION
		};
	}

}
