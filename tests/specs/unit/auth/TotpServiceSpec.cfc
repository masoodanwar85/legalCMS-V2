/**
 * Codes must match what authenticator apps make, so the RFC's own test
 * vectors are pinned, and the encryption of the stored secret is checked to
 * round-trip and to refuse a changed value.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	function beforeAll(){
		super.beforeAll();
		variables.totp     = getInstance( "TotpService@core" );
		variables.box      = getInstance( "SecretBox@core" );
		variables.settings = getInstance( "coldbox:moduleSettings:core" );
		variables.savedKey = structKeyExists( settings, "twoStepKey" ) ? settings.twoStepKey : "";
		// RFC 6238 appendix B uses the ASCII secret "12345678901234567890".
		variables.rfcSecret = totp.base32Encode( charsetDecode( "12345678901234567890", "utf-8" ) );
	}

	function afterAll(){
		settings.twoStepKey = savedKey;
		super.afterAll();
	}

	function run(){
		describe( "TotpService", function(){

			it( "makes the RFC 6238 SHA-1 codes (last six digits)", function(){
				// T = 59, 1111111109, 1111111111, 1234567890, 2000000000 seconds.
				expect( totp.codeAt( rfcSecret, 1 ) ).toBe( "287082" );
				expect( totp.codeAt( rfcSecret, 37037036 ) ).toBe( "081804" );
				expect( totp.codeAt( rfcSecret, 37037037 ) ).toBe( "050471" );
				expect( totp.codeAt( rfcSecret, 41152263 ) ).toBe( "005924" );
				expect( totp.codeAt( rfcSecret, 66666666 ) ).toBe( "279037" );
			} );

			it( "round-trips Base32", function(){
				var secret = totp.newSecret();

				expect( len( secret ) ).toBe( 32 );
				expect( totp.base32Encode( totp.base32Decode( secret ) ) ).toBe( secret );
			} );

			it( "accepts one step of drift either way and no more", function(){
				var secret = totp.newSecret();
				var step   = totp.stepAt();

				expect( totp.verify( secret, totp.codeAt( secret, step ) ) ).toBe( step );
				expect( totp.verify( secret, totp.codeAt( secret, step - 1 ) ) ).toBe( step - 1 );
				expect( totp.verify( secret, totp.codeAt( secret, step + 1 ) ) ).toBe( step + 1 );
				expect( totp.verify( secret, totp.codeAt( secret, step - 3 ) ) ).toBe( 0 );
			} );

			it( "refuses anything that is not six digits", function(){
				var secret = totp.newSecret();

				expect( totp.verify( secret, "" ) ).toBe( 0 );
				expect( totp.verify( secret, "12345" ) ).toBe( 0 );
				expect( totp.verify( secret, "abcdef" ) ).toBe( 0 );
			} );

			it( "gives an otpauth address with the secret and issuer", function(){
				var uri = totp.uriFor( "ABC234", "LegalCMS Demo", "a@b.test" );

				expect( uri ).toStartWith( "otpauth://totp/" );
				expect( uri ).toInclude( "secret=ABC234" );
				expect( uri ).toInclude( "period=30" );
			} );

		} );

		describe( "SecretBox", function(){

			it( "is not configured without a 32-byte key", function(){
				settings.twoStepKey = "";
				expect( box.isConfigured() ).toBeFalse();
				expect( () => box.seal( "x" ) ).toThrow( "Auth.TwoStepUnavailable" );

				settings.twoStepKey = toBase64( "too short" );
				expect( box.isConfigured() ).toBeFalse();
			} );

			it( "round-trips, never stores the plain value, and refuses a changed one", function(){
				settings.twoStepKey = toBase64( repeatString( "k", 32 ) );

				var sealed = box.seal( "JBSWY3DPEHPK3PXP" );

				expect( sealed ).notToInclude( "JBSWY3DPEHPK3PXP" );
				expect( box.seal( "JBSWY3DPEHPK3PXP" ) ).notToBe( sealed );
				expect( box.open( sealed ) ).toBe( "JBSWY3DPEHPK3PXP" );

				// One hex digit of the ciphertext changed.
				var hex     = binaryEncode( binaryDecode( sealed, "base64" ), "hex" );
				var digit   = mid( hex, 40, 1 ) == "0" ? "1" : "0";
				var changed = left( hex, 39 ) & digit & mid( hex, 41, len( hex ) );
				expect( () => box.open( binaryEncode( binaryDecode( changed, "hex" ), "base64" ) ) ).toThrow( "Auth.SecretUnreadable" );

				settings.twoStepKey = toBase64( repeatString( "j", 32 ) );
				expect( () => box.open( sealed ) ).toThrow( "Auth.SecretUnreadable" );
			} );

		} );
	}

}
