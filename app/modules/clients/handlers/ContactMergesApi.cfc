/**
 * Merging a contact recorded twice. It cannot be undone.
 *
 *     GET  /api/v1/contact-merges?keepId=&goneId=   contacts.merge   what it would do: { keep, gone, result, refusals }
 *     POST /api/v1/contact-merges                   contacts.merge   { keepId, goneId, keepVersion?, goneVersion? }: the kept contact
 *
 * See ContactMergeService for what is refused.
 */
component extends="core.models.api.ApiHandler" {

	property name="mergeService" inject="ContactMergeService@clients";

	variables.permissions = { "index" : "contacts.merge", "create" : "contacts.merge" };

	function index( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "keepId", "goneId" ] ) ) {
			return;
		}

		try {
			var planned = mergeService.plan( prc.currentFirm.getId(), idOf( rc.keepId ), idOf( rc.goneId ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		return respond( event = event, data = planned );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "keepId", "goneId" ] ) ) {
			return;
		}

		var user = { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };

		try {
			var kept = mergeService.merge( prc.currentFirm.getId(), user, rc, auditor( prc ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		return respond( event = event, data = kept );
	}

	private numeric function idOf( required any given ){
		return isSimpleValue( arguments.given ) && reFind( "^[0-9]{1,18}$", arguments.given ) ? val( arguments.given ) : 0;
	}

}
