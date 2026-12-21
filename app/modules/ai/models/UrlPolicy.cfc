/**
 * Whether the server may send a firm's request, and its key, to an address
 * the firm typed in (an "Other (OpenAI-compatible)" provider).
 *
 * The server makes the call, not the browser, so an address inside the
 * server's own network would let a firm reach machines it has no business
 * reaching (server-side request forgery). Production therefore takes only
 * https to a public address. Development also takes http and local
 * addresses, for a model run on the developer's own machine (Ollama).
 *
 * IPv6 addresses that carry an IPv4 one (NAT64, 6to4) are not unpacked;
 * production servers rarely route them, and the firewall covers the rest.
 *
 * Checked when the address is saved and again before every call, since a
 * name can be pointed somewhere else in between. Not a defence against a
 * name that changes between the check and the call itself; the outgoing
 * firewall is the defence for that.
 */
component singleton {

	property name="aiSettings" inject="coldbox:moduleSettings:ai";

	/**
	 * @return The address, tidied (no trailing slash).
	 * @throws Ai.InvalidBaseUrl
	 */
	string function check( required string address ){
		var given = trim( arguments.address );

		if ( !len( given ) ) {
			refuse( "Enter the service's address, for example https://example.com/v1." );
		}

		try {
			var uri = createObject( "java", "java.net.URI" ).init( given );
		} catch ( any e ) {
			refuse( "That is not a web address." );
		}

		var scheme = lCase( uri.getScheme() ?: "" );
		var host   = lCase( uri.getHost() ?: "" );

		if ( scheme != "https" && !( scheme == "http" && isDevelopment() ) ) {
			refuse( "The address must start with https://." );
		}

		if ( !len( host ) ) {
			refuse( "That address has no server name." );
		}

		// A key belongs in a header, never in the address.
		if ( !isNull( uri.getRawUserInfo() ) || !isNull( uri.getRawQuery() ) || !isNull( uri.getRawFragment() ) ) {
			refuse( "Leave out any user name, ? or ## part of the address." );
		}

		if ( !isDevelopment() ) {
			// Only the https port: any other would let a firm probe the
			// ports of a public machine from our server.
			if ( uri.getPort() != -1 && uri.getPort() != 443 ) {
				refuse( "Use the service's https address without a port number." );
			}
			refuseIfPrivate( host );
		}

		return reReplace( given, "/+$", "" );
	}

	boolean function isDevelopment(){
		return structKeyExists( variables.aiSettings, "environment" ) && variables.aiSettings.environment == "development";
	}

	private function refuseIfPrivate( required string host ){
		var bare = reReplace( arguments.host, "^\[|\]$", "", "all" );

		if ( bare == "localhost" || reFind( "\.(localhost|local|internal|lan|home|corp)$", bare ) ) {
			refuse( "That address is inside a private network. Use the service's public https address." );
		}

		try {
			var addresses = createObject( "java", "java.net.InetAddress" ).getAllByName( bare );
		} catch ( any e ) {
			refuse( "No server answers to that name." );
		}

		for ( var address in addresses ) {
			if ( address.isLoopbackAddress() || address.isSiteLocalAddress() || address.isLinkLocalAddress()
				|| address.isAnyLocalAddress() || address.isMulticastAddress() || isUniqueLocal( address )
				|| isReservedIpv4( address ) ) {
				refuse( "That address is inside a private network. Use the service's public https address." );
			}
		}
	}

	/**
	 * IPv4 ranges Java does not call private but that are not the public
	 * internet: 0/8, carrier-grade NAT 100.64/10 (which also holds a cloud
	 * metadata address, 100.100.100.200), 192.0.0/24, benchmarking 198.18/15,
	 * and 240/4 up to broadcast. Read from the dotted text so Java's signed
	 * bytes never come into it.
	 */
	private boolean function isReservedIpv4( required any address ){
		if ( arguments.address.getClass().getName() != "java.net.Inet4Address" ) {
			return false;
		}

		var parts  = listToArray( arguments.address.getHostAddress(), "." );
		var first  = val( parts[ 1 ] );
		var second = val( parts[ 2 ] );

		return first == 0
			|| ( first == 100 && second >= 64 && second <= 127 )
			|| ( first == 192 && second == 0 && val( parts[ 3 ] ) == 0 )
			|| ( first == 198 && ( second == 18 || second == 19 ) )
			|| first >= 240;
	}

	/** IPv6 fc00::/7, which Java's isSiteLocalAddress() does not count. */
	private boolean function isUniqueLocal( required any address ){
		return arguments.address.getClass().getName() == "java.net.Inet6Address"
			&& reFindNoCase( "^f[cd]", arguments.address.getHostAddress() ) > 0;
	}

	private function refuse( required string message ){
		throw( type = "Ai.InvalidBaseUrl", message = arguments.message, extendedInfo = "baseUrl" );
	}

}
