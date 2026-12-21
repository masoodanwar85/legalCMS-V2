/**
 * Seals a firm's AI provider keys for storage: Core's SecretBox cipher with
 * a key of its own (`AI_KEY_ENCRYPTION_KEY`), so rotating one does not
 * touch the other, and a leaked database dump alone gives away no API key.
 */
component singleton extends="core.models.auth.SecretBox" {

	property name="aiSettings" inject="coldbox:moduleSettings:ai";

	private string function keyText(){
		return structKeyExists( variables.aiSettings, "keyEncryptionKey" ) ? trim( variables.aiSettings.keyEncryptionKey ) : "";
	}

	private function missingKey(){
		throw(
			type         = "Ai.UnusableKeyStore",
			message      = "API keys cannot be saved on this server yet: AI_KEY_ENCRYPTION_KEY is not set. Ask whoever runs the server.",
			extendedInfo = "apiKey"
		);
	}

	private function unreadable(){
		throw( type = "Ai.UnusableStoredKey", message = "The saved API key could not be read. Enter the key again." );
	}

}
