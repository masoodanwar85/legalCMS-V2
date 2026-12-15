/**
 * A matter's timeline.
 *
 *     GET  /api/v1/matter-events?matterId=[&page=]   matters.view    newest first
 *     POST /api/v1/matter-events                     matters.manage  { matterId, summary, body? }  a note
 *
 * Entries are never edited or deleted.
 */
component extends="core.models.api.ApiHandler" {

	property name="timelineService" inject="TimelineService@matters";

	variables.permissions = {
		"index"  : "matters.view",
		"create" : "matters.manage"
	};

	function index( event, rc, prc ){
		if ( !structKeyExists( rc, "matterId" ) || !isSimpleValue( rc.matterId ) || !reFind( "^[0-9]{1,18}$", rc.matterId ) ) {
			return fail( event, 422, "invalid", "[matterId] is required.", { "matterId" : "This field is required." } );
		}

		var firmId = prc.currentFirm.getId();
		var viewer = currentUser( prc );

		try {
			var page = readPage( rc, timelineService.count( firmId, viewer, val( rc.matterId ) ), 50 );

			return respondPaged( event, timelineService.list( firmId, viewer, val( rc.matterId ), page.perPage, page.offset ), page );
		} catch ( any e ) {
			return failFromException( event, e );
		}
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId", "summary" ] ) ) {
			return;
		}

		try {
			var entries = timelineService.addNote( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "matter_note", val( rc.matterId ), {}, { "matterId" : val( rc.matterId ) } );

		return respond( event = event, data = entries, statusCode = 201 );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

}
