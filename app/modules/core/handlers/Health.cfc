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

	function index( event, rc, prc ){
		event.renderData(
			type = "json",
			data = {
				"data" : {
					"status"  : "ok",
					"name"    : "LegalCMS API",
					"version" : "v1"
				},
				"meta" : {}
			}
		);
	}

}
