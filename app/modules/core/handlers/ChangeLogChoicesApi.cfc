/**
 * What the change log can be narrowed by, for the screen's lists.
 *
 *     GET /api/v1/change-log-choices   audit.view
 *         { people: [ { id, name } ], types: [ "matter" ], timezone, limited }
 *
 * `limited` is true when an ethical wall keeps some entries from the reader.
 */
component extends="core.models.api.ApiHandler" {

	property name="reader" inject="ChangeLogReader@core";

	variables.permissions = { "show" : "audit.view" };

	function show( event, rc, prc ){
		return respond( event = event, data = reader.choices( prc.currentFirm, prc.currentUser.getId() ) );
	}

}
