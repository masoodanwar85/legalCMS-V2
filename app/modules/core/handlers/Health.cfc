/**
 * `GET /api/v1/health`
 *
 * The first endpoint the Vue app talks to, and the smallest proof that the
 * API, its routing and its response envelope work end to end.
 *
 * Every API response in this application is either
 * `{"data":…,"meta":…}` or `{"error":{"code":…,"message":…}}`, the same
 * envelope as myCFCMS. The shared `ApiHandler` that enforces it arrives with
 * authentication; until then this handler builds the envelope itself.
 */
component extends="coldbox.system.EventHandler" {

	property name="tenantContext"  inject="TenantContext@core";
	property name="healthRegistry" inject="HealthRegistry@core";

	/**
	 * Reports which firm, if any, the request's host resolved to. It reveals
	 * only the name and slug, which anyone who knows the host already knows,
	 * and it is the quickest way to check tenancy end to end:
	 * `curl -H "Host: demo.localhost" http://127.0.0.1:8600/api/v1/health`.
	 */
	function index( event, rc, prc ){
		var payload = {
			"status"  : "ok",
			"name"    : "LegalCMS API",
			"version" : "v1",
			// One word per module check, e.g. { malwareScanner : "ok" }.
			"checks"  : healthRegistry.run()
		};

		// Assigned separately rather than as a ternary inside the literal: without
		// full null support a null struct member is not representable on ACF, so
		// the key is simply absent when no firm was resolved.
		var firm = tenantContext.getCurrentTenantOrNull();
		if ( !isNull( firm ) ) {
			payload[ "firm" ] = { "name" : firm.getName(), "slug" : firm.getSlug() };
		}

		event.renderData( type = "json", data = { "data" : payload, "meta" : {} } );
	}

}
