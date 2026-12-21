/**
 * Encrypts a small secret (a two-step secret) for storage, with AES-256-GCM
 * and a key from the environment (`TWO_STEP_ENCRYPTION_KEY`, 32 bytes as
 * Base64). The key never touches the database, so a leaked dump alone cannot
 * produce a sign-in code.
 *
 * GCM rather than ACF's `encrypt()` defaults: it is authenticated, so a row
 * that was tampered with fails to decrypt instead of decrypting to rubbish.
 * Stored as Base64 of a fresh 12-byte IV followed by the ciphertext and tag.
 *
 * Another secret with its own key (the AI module's provider keys) extends
 * this and overrides `keyText()`, `missingKey()` and `unreadable()`, so the
 * cipher is written once and each secret can be rotated on its own.
 */
component singleton {

	property name="settings" inject="coldbox:moduleSettings:core";

	boolean function isConfigured(){
		return !isNull( keyBytes() );
	}

	string function seal( required string plain ){
		var iv = createObject( "java", "java.lang.reflect.Array" ).newInstance( createObject( "java", "java.lang.Byte" ).TYPE, 12 );

		createObject( "java", "java.security.SecureRandom" ).init().nextBytes( iv );

		var cipher = gcm( 1, iv );
		var sealed = cipher.doFinal( arguments.plain.getBytes( "UTF-8" ) );
		var out    = createObject( "java", "java.io.ByteArrayOutputStream" ).init();

		out.write( iv );
		out.write( sealed );

		return binaryEncode( out.toByteArray(), "base64" );
	}

	/** @throws Auth.SecretUnreadable when the key is wrong or the value was changed. */
	string function open( required string sealed ){
		requireKey();

		try {
			var all    = binaryDecode( arguments.sealed, "base64" );
			var arrays = createObject( "java", "java.util.Arrays" );
			var iv     = arrays.copyOfRange( all, 0, 12 );
			var body   = arrays.copyOfRange( all, 12, javacast( "int", len( all ) ) );

			return createObject( "java", "java.lang.String" ).init( gcm( 2, iv ).doFinal( body ), "UTF-8" );
		} catch ( any e ) {
			unreadable();
		}
	}

	/** @throws Auth.TwoStepUnavailable */
	function requireKey(){
		if ( !isConfigured() ) {
			missingKey();
		}

		return this;
	}

	/** The configured key as Base64 text, or "". */
	private string function keyText(){
		return structKeyExists( variables.settings, "twoStepKey" ) ? trim( variables.settings.twoStepKey ) : "";
	}

	private function missingKey(){
		throw( type = "Auth.TwoStepUnavailable", message = "Two-step sign-in is not set up on this server: TWO_STEP_ENCRYPTION_KEY is missing." );
	}

	private function unreadable(){
		throw( type = "Auth.SecretUnreadable", message = "A stored two-step secret could not be read." );
	}

	private function gcm( required numeric mode, required any iv ){
		requireKey();

		var key    = keyBytes();
		var cipher = createObject( "java", "javax.crypto.Cipher" ).getInstance( "AES/GCM/NoPadding" );

		cipher.init(
			javacast( "int", arguments.mode ),
			createObject( "java", "javax.crypto.spec.SecretKeySpec" ).init( key, "AES" ),
			createObject( "java", "javax.crypto.spec.GCMParameterSpec" ).init( javacast( "int", 128 ), arguments.iv )
		);

		return cipher;
	}

	/** The key, or null when it is missing or not 32 bytes of Base64. */
	private function keyBytes(){
		var configured = keyText();

		if ( !len( configured ) ) {
			return;
		}

		try {
			var bytes = binaryDecode( configured, "base64" );
		} catch ( any e ) {
			return;
		}

		if ( len( bytes ) != 32 ) {
			return;
		}

		return bytes;
	}

}
