/**
 * Contacts that may have been recorded twice.
 *
 *     GET /api/v1/contact-duplicates   contacts.merge
 *         { pairs: [ { reason: "name" | "number", contacts: [ a, b ] } ], more }
 */
component extends="core.models.api.ApiHandler" {

	property name="mergeService" inject="ContactMergeService@clients";

	variables.permissions = { "show" : "contacts.merge" };

	function show( event, rc, prc ){
		return respond( event = event, data = mergeService.likelyDuplicates( prc.currentFirm.getId() ) );
	}

}
