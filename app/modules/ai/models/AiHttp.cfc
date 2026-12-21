/**
 * Sends one request a protocol built, and hands back what came back.
 *
 * The only component here that touches the network, so a spec replaces it
 * and the rest is tested without one. Never throws for a failed call: a
 * provider that is down is an ordinary answer (`status` 0), and the gateway
 * moves on to the next.
 *
 * Redirects are not followed: the key is in a header, and following a
 * redirect would hand it to whatever host the reply named.
 */
component singleton {

	property name="aiSettings" inject="coldbox:moduleSettings:ai";

	/**
	 * @outgoing { method, url, headers, body } from a protocol. Not named
	 *           `request`, which is a ColdFusion scope.
	 * @return   { status, body, error }: status 0 when nothing answered.
	 */
	struct function send( required struct outgoing ){
		var response = {};
		var call     = arguments.outgoing;
		var timeout  = structKeyExists( variables.aiSettings, "timeoutSeconds" ) && val( variables.aiSettings.timeoutSeconds ) > 0
			? val( variables.aiSettings.timeoutSeconds )
			: 60;

		try {
			cfhttp( url = call.url, method = call.method, result = "response", timeout = timeout, redirect = false, charset = "utf-8", throwOnError = false ) {
				for ( var name in call.headers ) {
					cfhttpparam( type = "header", name = name, value = call.headers[ name ] );
				}
				if ( call.method == "POST" ) {
					cfhttpparam( type = "body", value = call.body );
				}
			}

			var status = val( response.statusCode ?: "" );
			var body   = structKeyExists( response, "fileContent" ) ? response.fileContent : "";

			// A reply with an unusual content type can arrive as bytes, or as a
			// Java stream; inside the try, so an odd body is an unanswered
			// call, not an exception that stops the gateway.
			if ( isBinary( body ) ) {
				body = charsetEncode( body, "utf-8" );
			} else if ( !isSimpleValue( body ) ) {
				body = body.toString( "UTF-8" );
			}
		} catch ( any e ) {
			return { "status" : 0, "body" : "", "error" : "The service could not be reached." };
		}

		return {
			"status" : status,
			"body"   : body,
			"error"  : status == 0 ? "The service did not answer in time, or could not be reached." : ""
		};
	}

}
