/**
 * The API's own two endpoints: what it is, and where a refusal lands.
 *
 * Everything else the API serves belongs to a module. Core owns the boundary,
 * the token, the error shape and the version prefix.
 */
component extends="core.models.api.ApiHandler" {

	// The root is reachable without a token: a client needs to ask what it is
	// talking to before it has credentials, and nothing here is firm data
	// beyond the name anyone visiting the host already knows.
	variables.publicActions = "index,refused";

	variables.permissions = { "$every" : "" };

	/**
	 * `GET /api/v1`
	 *
	 * A small discovery document. It does not enumerate routes, which would go
	 * stale the first time a module is installed.
	 */
	function index( event, rc, prc ){
		return respond(
			event = event,
			data  = {
				"name"    : "LegalCMS API",
				"version" : "v1",
				"firm"    : {
					"name" : prc.currentFirm.getName(),
					"slug" : prc.currentFirm.getSlug()
				},
				"authentication" : {
					"type"   : "bearer",
					"header" : "Authorization: Bearer <token>",
					"issue"  : "POST /api/v1/auth/login"
				}
			}
		);
	}

	/**
	 * Where `ApiHandler.fail()` sends a refused request. The response is
	 * already rendered; overriding to this event is what stops the original
	 * action from running.
	 */
	function refused( event, rc, prc ){
		return;
	}

}
