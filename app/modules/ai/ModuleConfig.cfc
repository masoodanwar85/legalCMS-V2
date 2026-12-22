/**
 * LegalCMS AI Module (plan module G01, AI foundation: providers)
 *
 * The AI services a firm uses, with the firm's own key for each, and one
 * way to ask them (`AiGateway`): enabled providers in the firm's order,
 * moving to the next when one fails, so an outage at one provider does not
 * stop the work.
 *
 * Not here yet, and needed before any client's document is sent: cost
 * tracking, a record of every run, and redaction of personal details. Until
 * they land nothing calls `AiGateway.complete()` with client data. See
 * docs/architecture/ai.md.
 *
 * Depends on Core only.
 */
component {

	this.title       = "LegalCMS AI";
	this.author      = "LegalCMS";
	this.description = "AI providers, the firm's keys for them, and the gateway that uses them.";
	this.version     = "0.1.0";

	this.cfmapping      = "ai";
	this.modelNamespace = "ai";
	this.autoMapModels  = true;

	this.entryPoint        = "";
	this.inheritEntryPoint = false;

	this.dependencies = [ "core" ];

	function configure(){
		settings = {
			// 32 random bytes as Base64. Seals each firm's provider keys at rest.
			// Without it no key can be saved (see AiKeyBox).
			"keyEncryptionKey" : getSystemSetting( "AI_KEY_ENCRYPTION_KEY", "" ),

			// Seconds to wait for one provider before moving to the next.
			"timeoutSeconds" : val( getSystemSetting( "AI_TIMEOUT_SECONDS", "60" ) ),

			// Development allows an http:// address for a local, OpenAI-compatible
			// server (Ollama, LM Studio). Production does not.
			"environment" : lCase( getSystemSetting( "ENVIRONMENT", "production" ) )
		};
	}

	function onLoad(){
		wirebox
			.getInstance( "ChangeLogAccess@core" )
			.registerOpen( [ "ai_provider" ] );

		wirebox
			.getInstance( "ApiRouteRegistry@core" )
			.resource(
				name          = "ai-providers",
				module        = "ai",
				handler       = "AiProvidersApi",
				only          = "index,show,create,update,remove",
				memberActions = "test,models"
			);
	}

}
