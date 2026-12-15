/**
 * The Australian jurisdictions, shared by every firm.
 *
 *     GET /api/v1/jurisdictions   setup.view
 *
 * Read-only: the list is seeded by the migration and is the same for all firms.
 */
component extends="core.models.api.ApiHandler" {

	property name="setup" inject="SetupService@setup";

	variables.permissions = { "index" : "setup.view" };

	function index( event, rc, prc ){
		return respond( event = event, data = setup.listJurisdictions() );
	}

}
