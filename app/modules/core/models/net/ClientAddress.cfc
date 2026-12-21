/**
 * The one answer to "what is this visitor's IP address?".
 *
 * By default it is the address the connection came from (`cgi.remote_addr`).
 * Behind a load balancer, Cloudflare or nginx that is the proxy, so every
 * visitor would share one address. `TRUSTED_PROXIES` names the proxies whose
 * `X-Forwarded-For` we believe. Empty, the header is ignored entirely.
 *
 * Read right to left: each proxy appends the address it saw, so the right-most
 * entries were written by our own proxies and the left-most by whoever sent the
 * request, who can put anything there. The visitor is the right-most entry
 * that is not one of our proxies.
 *
 * Takes plain strings, not the request, so a handler resolves it on the request
 * thread (`cgi` is empty in `cfthread`) and specs can drive it directly.
 */
component singleton {

	property name="settings" inject="coldbox:moduleSettings:core";

	/**
	 * @peer         The connection's address: `cgi.remote_addr`.
	 * @forwardedFor The `X-Forwarded-For` header, as received.
	 * @trusted      Comma-separated addresses and CIDR ranges; defaults to `TRUSTED_PROXIES`.
	 */
	string function resolve( required string peer, string forwardedFor = "", string trusted ){
		var proxies = rangesOf( structKeyExists( arguments, "trusted" ) ? arguments.trusted : configured() );
		var visitor = trim( arguments.peer );

		if ( !proxies.len() || !isTrusted( visitor, proxies ) ) {
			return visitor;
		}

		var hops = listToArray( arguments.forwardedFor, "," );

		for ( var i = hops.len(); i >= 1; i-- ) {
			var hop = trim( hops[ i ] );

			// A hop we cannot read means the chain cannot be trusted past it.
			if ( isNull( addressOf( hop ) ) ) {
				return trim( arguments.peer );
			}

			visitor = hop;

			if ( !isTrusted( hop, proxies ) ) {
				return hop;
			}
		}

		// Every hop was one of ours: the furthest one is as close as we can get.
		return visitor;
	}

	private string function configured(){
		return structKeyExists( variables.settings, "trustedProxies" ) ? variables.settings.trustedProxies : "";
	}

	/** Parses the trusted list; an entry that does not parse is left out, which trusts less, never more. */
	private array function rangesOf( required string list ){
		var ranges = [];

		for ( var entry in listToArray( arguments.list, ", " ) ) {
			var address = addressOf( listFirst( entry, "/" ) );

			if ( isNull( address ) ) {
				continue;
			}

			var bits   = arrayLen( address.getAddress() ) * 8;
			var prefix = find( "/", entry ) ? listRest( entry, "/" ) : bits;

			if ( !reFind( "^\d{1,3}$", prefix ) || prefix > bits ) {
				continue;
			}

			ranges.append( { "bits" : bits, "prefix" : prefix, "network" : leading( address, prefix ) } );
		}

		return ranges;
	}

	private boolean function isTrusted( required string ip, required array ranges ){
		var address = addressOf( arguments.ip );

		if ( isNull( address ) ) {
			return false;
		}

		var bits = arrayLen( address.getAddress() ) * 8;

		for ( var range in arguments.ranges ) {
			if ( range.bits == bits && leading( address, range.prefix ).equals( range.network ) ) {
				return true;
			}
		}

		return false;
	}

	/** The first `prefix` bits of the address, as a number. */
	private function leading( required address, required numeric prefix ){
		var raw = arguments.address.getAddress();

		return createObject( "java", "java.math.BigInteger" )
			.init( javaCast( "int", 1 ), raw )
			.shiftRight( javaCast( "int", arrayLen( raw ) * 8 - arguments.prefix ) );
	}

	/**
	 * An IP literal as a java.net.InetAddress, or null. Only literals reach
	 * `getByName`: given anything else, including text starting with a dot,
	 * it would look the name up in DNS. A `:port` suffix is not accepted.
	 */
	private function addressOf( required string text ){
		var ip = trim( arguments.text );

		var isV4 = reFind( "^\d{1,3}(\.\d{1,3}){3}$", ip ) > 0;

		if ( isV4 ) {
			for ( var octet in listToArray( ip, "." ) ) {
				if ( octet > 255 ) {
					return;
				}
			}
		} else if ( !reFind( "^[0-9A-Fa-f:][0-9A-Fa-f:.]*$", ip ) || !find( ":", ip ) ) {
			return;
		}

		try {
			return createObject( "java", "java.net.InetAddress" ).getByName( ip );
		} catch ( any e ) {
			return;
		}
	}

}
