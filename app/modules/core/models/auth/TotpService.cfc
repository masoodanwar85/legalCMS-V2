/**
 * Time-based one-time codes (RFC 6238), as authenticator apps make them:
 * HMAC-SHA1, 6 digits, 30-second steps, one step of clock drift either way.
 *
 * Pure: no storage, no clock it owns. `verify` says which step a code matched,
 * and the caller refuses a step it has already accepted, which is what stops
 * a code being used twice inside its window.
 */
component singleton {

	variables.ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
	variables.PERIOD   = 30;
	variables.DIGITS   = 6;
	variables.DRIFT    = 1;

	/** 20 random bytes (160 bits, RFC 4226's recommendation), Base32. */
	string function newSecret(){
		var bytes = createObject( "java", "java.lang.reflect.Array" ).newInstance( createObject( "java", "java.lang.Byte" ).TYPE, 20 );

		createObject( "java", "java.security.SecureRandom" ).init().nextBytes( bytes );

		return base32Encode( bytes );
	}

	/** The step a moment falls in: whole 30-second periods since 1970 UTC. */
	numeric function stepAt( date moment = now() ){
		var millis = arguments.moment.getTime();

		return int( millis / 1000 / variables.PERIOD );
	}

	string function codeAt( required string secret, required numeric step ){
		var key = createObject( "java", "javax.crypto.spec.SecretKeySpec" ).init( base32Decode( arguments.secret ), "HmacSHA1" );
		var mac = createObject( "java", "javax.crypto.Mac" ).getInstance( "HmacSHA1" );

		mac.init( key );

		var counter = createObject( "java", "java.nio.ByteBuffer" ).allocate( 8 ).putLong( javacast( "long", arguments.step ) ).array();
		var digest  = mac.doFinal( counter );
		var offset  = bitAnd( digest[ 20 ], 15 );
		var binary  = bitOr(
			bitOr( bitSHLN( bitAnd( digest[ offset + 1 ], 127 ), 24 ), bitSHLN( bitAnd( digest[ offset + 2 ], 255 ), 16 ) ),
			bitOr( bitSHLN( bitAnd( digest[ offset + 3 ], 255 ), 8 ), bitAnd( digest[ offset + 4 ], 255 ) )
		);
		var code = toString( binary mod ( 10 ^ variables.DIGITS ) );

		return repeatString( "0", variables.DIGITS - len( code ) ) & code;
	}

	/**
	 * @return The step the code matched, or 0 when it matches none in the window.
	 */
	numeric function verify( required string secret, required string code, date moment = now() ){
		var given = reReplace( arguments.code, "\s", "", "all" );

		if ( !reFind( "^[0-9]{#variables.DIGITS#}$", given ) ) {
			return 0;
		}

		var current = stepAt( arguments.moment );

		for ( var step = current - variables.DRIFT; step <= current + variables.DRIFT; step++ ) {
			// Constant-time comparison: no early exit for a guesser to time.
			if ( createObject( "java", "java.security.MessageDigest" ).isEqual( codeAt( arguments.secret, step ).getBytes(), given.getBytes() ) ) {
				return step;
			}
		}

		return 0;
	}

	/** What an authenticator app reads from the QR code. */
	string function uriFor( required string secret, required string issuer, required string account ){
		var label = encodeForURL( arguments.issuer ) & ":" & encodeForURL( arguments.account );

		return "otpauth://totp/#label#?secret=#arguments.secret#&issuer=#encodeForURL( arguments.issuer )#&algorithm=SHA1&digits=#variables.DIGITS#&period=#variables.PERIOD#";
	}

	string function base32Encode( required any bytes ){
		var out    = "";
		var buffer = 0;
		var bits   = 0;

		for ( var i = 1; i <= len( arguments.bytes ); i++ ) {
			buffer = bitOr( bitSHLN( buffer, 8 ), bitAnd( arguments.bytes[ i ], 255 ) );
			bits += 8;

			while ( bits >= 5 ) {
				out &= mid( variables.ALPHABET, bitAnd( bitSHRN( buffer, bits - 5 ), 31 ) + 1, 1 );
				bits -= 5;
			}

			buffer = bitAnd( buffer, bitSHLN( 1, bits ) - 1 );
		}

		if ( bits > 0 ) {
			out &= mid( variables.ALPHABET, bitAnd( bitSHLN( buffer, 5 - bits ), 31 ) + 1, 1 );
		}

		return out;
	}

	binary function base32Decode( required string text ){
		var clean  = uCase( reReplace( arguments.text, "[\s=]", "", "all" ) );
		var out    = createObject( "java", "java.io.ByteArrayOutputStream" ).init();
		var buffer = 0;
		var bits   = 0;

		for ( var i = 1; i <= len( clean ); i++ ) {
			var value = find( mid( clean, i, 1 ), variables.ALPHABET ) - 1;

			if ( value < 0 ) {
				throw( type = "Auth.InvalidSecret", message = "Not a Base32 secret." );
			}

			buffer = bitOr( bitSHLN( buffer, 5 ), value );
			bits += 5;

			if ( bits >= 8 ) {
				out.write( javacast( "int", bitAnd( bitSHRN( buffer, bits - 8 ), 255 ) ) );
				bits -= 8;
				buffer = bitAnd( buffer, bitSHLN( 1, bits ) - 1 );
			}
		}

		return out.toByteArray();
	}

}
