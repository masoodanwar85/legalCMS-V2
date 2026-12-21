/**
 * Google's Gemini API (`generateContent`), with the key in a header rather
 * than the `?key=` query string, so it stays out of any log of the URL.
 */
component singleton extends="ai.models.protocols.BaseProtocol" {

	struct function completionRequest( required struct target, required struct prompt ){
		var body = {
			"contents" : [ { "role" : "user", "parts" : [ { "text" : arguments.prompt.user } ] } ]
		};

		if ( len( arguments.prompt.system ) ) {
			body[ "systemInstruction" ] = { "parts" : [ { "text" : arguments.prompt.system } ] };
		}
		body[ "generationConfig" ] = { "maxOutputTokens" : javacast( "int", arguments.prompt.maxTokens ) };

		return {
			"method"  : "POST",
			"url"     : base( arguments.target ) & "/models/" & modelId( arguments.target.model ) & ":generateContent",
			"headers" : headers( arguments.target ),
			"body"    : json.encode( body )
		};
	}

	struct function readCompletion( required string body ){
		var parsed = parse( arguments.body );
		var parts  = [];
		var stop   = "";

		if ( structKeyExists( parsed, "candidates" ) && isArray( parsed.candidates ) && parsed.candidates.len() ) {
			var candidate = parsed.candidates[ 1 ];

			if ( isStruct( candidate ) ) {
				stop = textAt( candidate, "finishReason" );

				if ( structKeyExists( candidate, "content" ) && isStruct( candidate.content )
					&& structKeyExists( candidate.content, "parts" ) && isArray( candidate.content.parts ) ) {
					for ( var part in candidate.content.parts ) {
						// `thought` parts are the model's working, not its answer.
						if ( isStruct( part ) && !( structKeyExists( part, "thought" ) && isBoolean( part.thought ) && part.thought ) ) {
							parts.append( textAt( part, "text" ) );
						}
					}
				}
			}
		}

		var usage = structKeyExists( parsed, "usageMetadata" ) && isStruct( parsed.usageMetadata ) ? parsed.usageMetadata : {};

		return {
			"text"         : parts.toList( "" ),
			"inputTokens"  : count( usage, "promptTokenCount" ),
			"outputTokens" : count( usage, "candidatesTokenCount" ),
			"stopReason"   : stop
		};
	}

	struct function modelsRequest( required struct target ){
		return {
			"method"  : "GET",
			"url"     : base( arguments.target ) & "/models?pageSize=1000",
			"headers" : headers( arguments.target ),
			"body"    : ""
		};
	}

	/** Only the models that can write text: the list also holds embedding models. */
	array function readModels( required string body ){
		var parsed = parse( arguments.body );
		var ids    = [];

		if ( structKeyExists( parsed, "models" ) && isArray( parsed.models ) ) {
			for ( var entry in parsed.models ) {
				if ( !isStruct( entry ) ) {
					continue;
				}

				var methods = structKeyExists( entry, "supportedGenerationMethods" ) && isArray( entry.supportedGenerationMethods )
					? entry.supportedGenerationMethods
					: [];

				if ( methods.findNoCase( "generateContent" ) ) {
					ids.append( modelId( textAt( entry, "name" ) ) );
				}
			}
		}

		return tidy( ids );
	}

	/** `models/gemini-x` and `gemini-x` are the same model. */
	string function modelId( required string model ){
		return reReplace( arguments.model, "^models/", "" );
	}

	private struct function headers( required struct target ){
		return { "Content-Type" : "application/json", "x-goog-api-key" : arguments.target.apiKey };
	}

}
