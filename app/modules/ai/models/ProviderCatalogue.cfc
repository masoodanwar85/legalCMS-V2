/**
 * The AI services a firm can add, and how each is spoken to.
 *
 * Three wire protocols cover them: OpenAI's chat completions (which many
 * others copy), Anthropic's Messages API and Google's Gemini API. A service
 * that speaks OpenAI's protocol is a row here, not new code.
 *
 * `baseUrl` is fixed for a named service, so a firm's key is only ever sent
 * to that service's own address. Only "Other (OpenAI-compatible)" takes an
 * address, and `UrlPolicy` checks it.
 *
 * `tokenParam`: OpenAI's newer models take `max_completion_tokens` and
 * refuse `max_tokens`; most compatible servers know only `max_tokens`.
 *
 * No model ids are listed. They change every few months, so a firm picks
 * one from what its key can reach (`AiProviderService.listModels()`).
 */
component singleton {

	variables.KINDS = [
		{
			"kind"       : "openai",
			"label"      : "OpenAI",
			"protocol"   : "openai",
			"baseUrl"    : "https://api.openai.com/v1",
			"tokenParam" : "max_completion_tokens",
			"keyNeeded"  : true,
			"ownUrl"     : false
		},
		{
			"kind"       : "anthropic",
			"label"      : "Anthropic (Claude)",
			"protocol"   : "anthropic",
			"baseUrl"    : "https://api.anthropic.com/v1",
			"tokenParam" : "max_tokens",
			"keyNeeded"  : true,
			"ownUrl"     : false
		},
		{
			"kind"       : "gemini",
			"label"      : "Google Gemini",
			"protocol"   : "gemini",
			"baseUrl"    : "https://generativelanguage.googleapis.com/v1beta",
			"tokenParam" : "maxOutputTokens",
			"keyNeeded"  : true,
			"ownUrl"     : false
		},
		{
			"kind"       : "mistral",
			"label"      : "Mistral",
			"protocol"   : "openai",
			"baseUrl"    : "https://api.mistral.ai/v1",
			"tokenParam" : "max_tokens",
			"keyNeeded"  : true,
			"ownUrl"     : false
		},
		{
			"kind"       : "deepseek",
			"label"      : "DeepSeek",
			"protocol"   : "openai",
			"baseUrl"    : "https://api.deepseek.com/v1",
			"tokenParam" : "max_tokens",
			"keyNeeded"  : true,
			"ownUrl"     : false
		},
		{
			"kind"       : "xai",
			"label"      : "xAI (Grok)",
			"protocol"   : "openai",
			"baseUrl"    : "https://api.x.ai/v1",
			"tokenParam" : "max_tokens",
			"keyNeeded"  : true,
			"ownUrl"     : false
		},
		{
			"kind"       : "groq",
			"label"      : "Groq",
			"protocol"   : "openai",
			"baseUrl"    : "https://api.groq.com/openai/v1",
			"tokenParam" : "max_tokens",
			"keyNeeded"  : true,
			"ownUrl"     : false
		},
		{
			"kind"       : "openai_compatible",
			"label"      : "Other (OpenAI-compatible)",
			"protocol"   : "openai",
			"baseUrl"    : "",
			"tokenParam" : "max_tokens",
			// A local server (Ollama, LM Studio) often needs none.
			"keyNeeded"  : false,
			"ownUrl"     : true
		}
	];

	/** Every kind, in the order a person is offered them. */
	array function all(){
		return duplicate( variables.KINDS );
	}

	boolean function has( required string kind ){
		for ( var definition in variables.KINDS ) {
			if ( definition.kind == arguments.kind ) {
				return true;
			}
		}

		return false;
	}

	/** @throws Ai.InvalidKind */
	struct function get( required string kind ){
		for ( var definition in variables.KINDS ) {
			if ( definition.kind == arguments.kind ) {
				return duplicate( definition );
			}
		}

		throw( type = "Ai.InvalidKind", message = "That is not a provider this system knows.", extendedInfo = "kind" );
	}

}
