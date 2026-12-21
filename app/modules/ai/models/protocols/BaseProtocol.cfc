/**
 * What every wire protocol has in common: reading a provider's JSON, and
 * finding the message in its error body.
 *
 * A protocol only builds requests and reads replies. It never sends
 * anything (that is `AiHttp`), so each one can be tested without a network
 * or a key.
 *
 *     target : { baseUrl, apiKey, model, tokenParam }
 *     prompt : { system, user, maxTokens }
 *
 * A request is `{ method, url, headers, body }`; a completion read back is
 * `{ text, inputTokens, outputTokens, stopReason }`.
 */
component {

	property name="json" inject="Json@ai";

	/** The provider's own explanation, or "" when it gave none. */
	string function errorMessage( required string body ){
		var parsed = parse( arguments.body );

		if ( structKeyExists( parsed, "error" ) ) {
			var error = parsed.error;

			if ( isStruct( error ) && structKeyExists( error, "message" ) && isSimpleValue( error.message ) ) {
				return toString( error.message );
			}
			if ( isSimpleValue( error ) ) {
				return toString( error );
			}
		}

		return "";
	}

	/** The body as a struct; empty when it is not a JSON object. */
	struct function parse( required string body ){
		if ( !isJSON( arguments.body ) ) {
			return {};
		}

		var parsed = deserializeJSON( arguments.body );

		return isStruct( parsed ) ? parsed : {};
	}

	/** A whole number from a reply, 0 when it is missing or not a number. */
	numeric function count( required struct holder, required string key ){
		if ( !structKeyExists( arguments.holder, arguments.key ) ) {
			return 0;
		}

		var value = arguments.holder[ arguments.key ];

		return isSimpleValue( value ) && isNumeric( value ) ? int( value ) : 0;
	}

	/** The string at a key, "" when it is missing or not text. */
	string function textAt( required struct holder, required string key ){
		if ( !structKeyExists( arguments.holder, arguments.key ) ) {
			return "";
		}

		var value = arguments.holder[ arguments.key ];

		return isSimpleValue( value ) ? toString( value ) : "";
	}

	/** The model id as the provider lists it. Gemini's own drops a `models/` prefix. */
	string function modelId( required string model ){
		return arguments.model;
	}

	/** The base URL with no trailing slash. */
	string function base( required struct target ){
		return reReplace( arguments.target.baseUrl, "/+$", "" );
	}

	/** Sorted and without repeats. */
	array function tidy( required array ids ){
		var seen = {};

		for ( var id in arguments.ids ) {
			if ( len( id ) ) {
				seen[ id ] = true;
			}
		}

		var out = structKeyArray( seen );

		out.sort( "textnocase" );

		return out;
	}

}
