/**
 * The three wire protocols build the requests each provider expects and read
 * its replies, without a network or a key; and request bodies keep every
 * value's type.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.KEY = "sk-zzt-0123456789abcdefWXYZ";

	function beforeAll(){
		super.beforeAll();
		variables.json      = getInstance( "Json@ai" );
		variables.openai    = getInstance( "OpenAiProtocol@ai" );
		variables.anthropic = getInstance( "AnthropicProtocol@ai" );
		variables.gemini    = getInstance( "GeminiProtocol@ai" );
		variables.prompt    = { "system" : "You draft.", "user" : "Say ""hi""" & chr( 10 ) & "2024", "maxTokens" : 50 };
	}

	function afterAll(){
		super.afterAll();
	}

	function run(){
		describe( "Request bodies", function(){

			it( "keep text as text, even when it looks like a number or a boolean", function(){
				var out = deserializeJSON( json.encode( { "a" : "2024", "b" : "yes", "c" : javacast( "int", 7 ), "d" : javacast( "boolean", true ) } ) );

				expect( json.encode( { "a" : "2024" } ) ).toBe( "{""a"":""2024""}" );
				expect( json.encode( { "b" : "yes" } ) ).toBe( "{""b"":""yes""}" );
				expect( json.encode( { "c" : javacast( "int", 7 ) } ) ).toBe( "{""c"":7}" );
				expect( json.encode( { "d" : javacast( "boolean", true ) } ) ).toBe( "{""d"":true}" );
				expect( out.a ).toBe( "2024" );
			} );

			it( "escape quotes, backslashes and control characters", function(){
				var text = "a""b\c" & chr( 10 ) & chr( 9 ) & chr( 1 );

				expect( json.text( text ) ).toBe( """a\""b\\c\n\t\u0001""" );
				expect( deserializeJSON( json.encode( [ text ] ) )[ 1 ] ).toBe( text );
			} );

		} );

		describe( "OpenAI and compatible services", function(){

			it( "send chat completions with the key as a bearer token and the right token field", function(){
				var sent = openai.completionRequest( target( "https://api.openai.com/v1/", "gpt-zzt", "max_completion_tokens" ), prompt );
				var body    = deserializeJSON( sent.body );

				expect( sent.method ).toBe( "POST" );
				expect( sent.url ).toBe( "https://api.openai.com/v1/chat/completions" );
				expect( sent.headers.Authorization ).toBe( "Bearer " & KEY );
				expect( body.model ).toBe( "gpt-zzt" );
				expect( body.messages[ 1 ].role ).toBe( "system" );
				expect( body.messages[ 2 ].content ).toBe( prompt.user );
				expect( body.max_completion_tokens ).toBe( 50 );
				expect( body ).notToHaveKey( "max_tokens" );
				expect( body ).notToHaveKey( "temperature" );
			} );

			it( "send no Authorization header when a local server needs no key", function(){
				var sent = openai.completionRequest( target( "http://localhost:11434/v1", "llama", "max_tokens", "" ), prompt );

				expect( sent.headers ).notToHaveKey( "Authorization" );
				expect( deserializeJSON( sent.body ).max_tokens ).toBe( 50 );
			} );

			it( "read the answer, the token counts and the models", function(){
				var answer = openai.readCompletion( '{"choices":[{"message":{"role":"assistant","content":"Draft"},"finish_reason":"stop"}],"usage":{"prompt_tokens":12,"completion_tokens":3}}' );

				expect( answer.text ).toBe( "Draft" );
				expect( answer.inputTokens ).toBe( 12 );
				expect( answer.outputTokens ).toBe( 3 );
				expect( answer.stopReason ).toBe( "stop" );
				expect( openai.readModels( '{"data":[{"id":"b"},{"id":"a"},{"id":"a"}]}' ) ).toBe( [ "a", "b" ] );
				expect( openai.errorMessage( '{"error":{"message":"Incorrect API key provided"}}' ) ).toBe( "Incorrect API key provided" );
			} );

			it( "read a reply that is not JSON as empty, rather than failing", function(){
				expect( openai.readCompletion( "<html>Bad gateway</html>" ).text ).toBe( "" );
				expect( openai.readModels( "" ) ).toBe( [] );
				expect( openai.errorMessage( "oops" ) ).toBe( "" );
			} );

		} );

		describe( "Anthropic (Claude)", function(){

			it( "send the Messages API with the key, the API version and no sampling settings", function(){
				var sent = anthropic.completionRequest( target( "https://api.anthropic.com/v1", "claude-zzt", "max_tokens" ), prompt );
				var body    = deserializeJSON( sent.body );

				expect( sent.url ).toBe( "https://api.anthropic.com/v1/messages" );
				expect( sent.headers[ "x-api-key" ] ).toBe( KEY );
				expect( sent.headers[ "anthropic-version" ] ).toBe( "2026-10-21" );
				expect( sent.headers ).notToHaveKey( "Authorization" );
				expect( body.system ).toBe( "You draft." );
				expect( body.messages[ 1 ].role ).toBe( "user" );
				expect( body.max_tokens ).toBe( 50 );
				expect( body ).notToHaveKey( "temperature" );
			} );

			it( "read only the text blocks, and a refusal as no text", function(){
				var answer  = anthropic.readCompletion( '{"content":[{"type":"thinking","thinking":""},{"type":"text","text":"Dra"},{"type":"text","text":"ft"}],"stop_reason":"end_turn","usage":{"input_tokens":9,"output_tokens":2}}' );
				var refused = anthropic.readCompletion( '{"content":[],"stop_reason":"refusal"}' );

				expect( answer.text ).toBe( "Draft" );
				expect( answer.inputTokens ).toBe( 9 );
				expect( refused.text ).toBe( "" );
				expect( refused.stopReason ).toBe( "refusal" );
				expect( anthropic.readModels( '{"data":[{"id":"claude-b"},{"id":"claude-a"}]}' ) ).toBe( [ "claude-a", "claude-b" ] );
			} );

		} );

		describe( "Google Gemini", function(){

			it( "send generateContent with the key in a header, never in the address", function(){
				var sent = gemini.completionRequest( target( "https://generativelanguage.googleapis.com/v1beta", "models/gemini-zzt", "maxOutputTokens" ), prompt );
				var body    = deserializeJSON( sent.body );

				expect( sent.url ).toBe( "https://generativelanguage.googleapis.com/v1beta/models/gemini-zzt:generateContent" );
				expect( sent.url ).notToInclude( KEY );
				expect( sent.headers[ "x-goog-api-key" ] ).toBe( KEY );
				expect( body.contents[ 1 ].parts[ 1 ].text ).toBe( prompt.user );
				expect( body.systemInstruction.parts[ 1 ].text ).toBe( "You draft." );
				expect( body.generationConfig.maxOutputTokens ).toBe( 50 );
			} );

			it( "read the answer without the model's thoughts, and list only text models", function(){
				var answer = gemini.readCompletion( '{"candidates":[{"content":{"parts":[{"text":"thinking","thought":true},{"text":"Draft"}]},"finishReason":"STOP"}],"usageMetadata":{"promptTokenCount":5,"candidatesTokenCount":1}}' );
				var models = gemini.readModels( '{"models":[{"name":"models/gemini-b","supportedGenerationMethods":["generateContent"]},{"name":"models/embed-a","supportedGenerationMethods":["embedContent"]}]}' );

				expect( answer.text ).toBe( "Draft" );
				expect( answer.outputTokens ).toBe( 1 );
				expect( models ).toBe( [ "gemini-b" ] );
				expect( gemini.modelId( "models/gemini-b" ) ).toBe( "gemini-b" );
			} );

		} );
	}

	private struct function target( required string baseUrl, required string model, required string tokenParam, string apiKey = KEY ){
		return { "baseUrl" : arguments.baseUrl, "apiKey" : arguments.apiKey, "model" : arguments.model, "tokenParam" : arguments.tokenParam };
	}

}
