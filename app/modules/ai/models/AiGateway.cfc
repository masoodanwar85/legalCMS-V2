/**
 * The one way the rest of the system asks an AI for text.
 *
 * Tries the firm's enabled providers in their order and returns the first
 * answer. A provider that is down, refuses the key, is out of credit, or
 * answers with nothing is passed over for the next, so one outage does not
 * stop the work (G01's acceptance test). Disabled providers are never used.
 *
 * Callers must treat `Ai.NotConfigured` and `Ai.Unavailable` as ordinary:
 * the person carries on without the draft, by hand.
 *
 * Not yet for client data. Cost tracking, the record of each run and
 * redaction of personal details come next (G01); until then this is
 * called only by tests. Whatever calls it then saves the answer as a
 * proposal for a person to check, never as a decision (AGENTS.md).
 */
component singleton {

	property name="repository" inject="AiProviderRepository@ai";
	property name="providers"  inject="AiProviderService@ai";
	property name="sender"     inject="AiHttp@ai";
	property name="log"        inject="logbox:logger:{this}";

	variables.DEFAULT_MAX_TOKENS = 1024;

	/** Is any provider switched on? A screen can hide an AI button when not. */
	boolean function isAvailable( required numeric firmId ){
		return !repository.enabledInOrder( arguments.firmId ).isEmpty();
	}

	/**
	 * @prompt { user, system?, maxTokens? }
	 * @return { text, providerId, providerName, kind, model, inputTokens, outputTokens, stopReason, passedOver }
	 *         `passedOver` lists each provider tried first and why it failed.
	 * @throws Ai.InvalidPrompt, Ai.NotConfigured, Ai.Unavailable
	 */
	struct function complete( required numeric firmId, required struct prompt ){
		var ask = normalise( arguments.prompt );
		var enabled = repository.enabledInOrder( arguments.firmId );

		if ( enabled.isEmpty() ) {
			throw( type = "Ai.NotConfigured", message = "No AI provider is switched on for this firm." );
		}

		var passedOver = [];

		for ( var record in enabled ) {
			var reason = "";

			try {
				var target   = providers.targetFor( arguments.firmId, record );
				var protocol = providers.protocolFor( record.kind );
				var reply    = variables.sender.send( outgoing = protocol.completionRequest( target, ask ) );

				if ( reply.status == 200 ) {
					var answer = protocol.readCompletion( reply.body );

					if ( len( trim( answer.text ) ) ) {
						return {
							"text"         : answer.text,
							"providerId"   : record.id,
							"providerName" : record.name,
							"kind"         : record.kind,
							"model"        : record.model,
							"inputTokens"  : answer.inputTokens,
							"outputTokens" : answer.outputTokens,
							"stopReason"   : answer.stopReason,
							"passedOver"   : passedOver
						};
					}

					reason = "Answered with no text" & ( len( answer.stopReason ) ? " (#answer.stopReason#)." : "." );
				} else {
					reason = providers.describeFailure( reply, protocol, target.apiKey );
				}
			} catch ( any e ) {
				// Our own refusals (a key that will not open, an address now
				// private) pass over this provider. Anything else is a bug.
				if ( !reFind( "^Ai\.", e.type ?: "" ) ) {
					rethrow;
				}
				reason = e.message;
			}

			log.warn( "AI provider #record.id# (#record.kind#) passed over for firm #arguments.firmId#: #reason#" );
			passedOver.append( { "providerId" : record.id, "providerName" : record.name, "reason" : reason } );
		}

		throw(
			type    = "Ai.Unavailable",
			message = "None of the firm's AI providers answered.",
			detail  = passedOver.map( ( p ) => p.providerName & ": " & p.reason ).toList( "; " )
		);
	}

	private struct function normalise( required struct prompt ){
		var user   = structKeyExists( arguments.prompt, "user" ) && isSimpleValue( arguments.prompt.user ) ? toString( arguments.prompt.user ) : "";
		var system = structKeyExists( arguments.prompt, "system" ) && isSimpleValue( arguments.prompt.system ) ? toString( arguments.prompt.system ) : "";
		var tokens = structKeyExists( arguments.prompt, "maxTokens" ) && isNumeric( arguments.prompt.maxTokens ) ? int( arguments.prompt.maxTokens ) : variables.DEFAULT_MAX_TOKENS;

		if ( !len( trim( user ) ) ) {
			throw( type = "Ai.InvalidPrompt", message = "There is nothing to ask." );
		}
		if ( tokens < 1 ) {
			throw( type = "Ai.InvalidPrompt", message = "maxTokens must be at least 1." );
		}

		return { "user" : user, "system" : system, "maxTokens" : tokens };
	}

}
