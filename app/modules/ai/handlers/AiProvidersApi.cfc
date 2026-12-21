/**
 * The firm's AI providers.
 *
 *     GET    /api/v1/ai-providers             list; meta.kinds: the services that can be added
 *     POST   /api/v1/ai-providers             { kind, name?, model?, baseUrl?, apiKey?, isEnabled?, priority? }
 *     GET    /api/v1/ai-providers/:id
 *     PATCH  /api/v1/ai-providers/:id         any of the above but kind, version?, removeKey?
 *     DELETE /api/v1/ai-providers/:id
 *     POST   /api/v1/ai-providers/:id/test    check the key and model (spends nothing)
 *     POST   /api/v1/ai-providers/:id/models  the models the key can use
 *
 * All ai.providers.manage, the owner's by default. No response ever holds
 * a key: `hasKey` and `keyHint` (the last four characters) say which one
 * is saved.
 */
component extends="core.models.api.ApiHandler" {

	property name="providers" inject="AiProviderService@ai";

	variables.permissions = { "$every" : "ai.providers.manage" };

	function index( event, rc, prc ){
		return respond(
			event = event,
			data  = providers.list( prc.currentFirm.getId() ),
			meta  = { "kinds" : providers.kinds() }
		);
	}

	function show( event, rc, prc ){
		try {
			return respond( event = event, data = providers.get( prc.currentFirm.getId(), val( rc.id ?: 0 ) ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "kind" ] ) ) {
			return;
		}

		var made = {};

		try {
			made = providers.create( prc.currentFirm.getId(), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "ai_provider", made.id, {}, made );

		return respond( event = event, data = made, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var firmId = prc.currentFirm.getId();
		var before = {};
		var after  = {};

		try {
			before = providers.get( firmId, val( rc.id ?: 0 ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			after = providers.update( firmId, before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "ai_provider", before.id, before, after );

		return respond( event = event, data = after );
	}

	function remove( event, rc, prc ){
		var before = {};

		try {
			before = providers.get( prc.currentFirm.getId(), val( rc.id ?: 0 ) );
			providers.remove( prc.currentFirm.getId(), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "ai_provider", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	function test( event, rc, prc ){
		var before = {};
		var result = {};

		try {
			before = providers.get( prc.currentFirm.getId(), val( rc.id ?: 0 ) );
			result = providers.test( prc.currentFirm.getId(), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "test", "ai_provider", before.id, before, result.provider );

		return respond( event = event, data = result );
	}

	function models( event, rc, prc ){
		try {
			return respond( event = event, data = providers.listModels( prc.currentFirm.getId(), val( rc.id ?: 0 ) ) );
		} catch ( any e ) {
			// The provider said no: its reason is for the person, and it is
			// not our server's fault, so not a 500.
			if ( ( e.type ?: "" ) == "Ai.ProviderFailed" ) {
				return fail( event, 502, "provider_failed", e.message );
			}
			return failFromException( event, e );
		}
	}

}
