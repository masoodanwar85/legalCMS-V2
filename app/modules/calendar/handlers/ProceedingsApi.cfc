/**
 * Court proceedings.
 *
 *     GET   /api/v1/proceedings?matterId=      proceedings.view    the matter's proceedings
 *     GET   /api/v1/proceedings/:id            proceedings.view    with matters, parties, hearings, orders and their
 *                                                                  obligations, filings, service and deadlines
 *     POST  /api/v1/proceedings                proceedings.manage  { matterId, title, courtName, registry?, division?,
 *                                                                    fileNumber?, jurisdictionId?, status?, commencedOn?, notes? }
 *     PATCH /api/v1/proceedings/:id            proceedings.manage  any of those but matterId, version?
 *
 * Visible to a user who can see one of its matters; otherwise 404.
 */
component extends="core.models.api.ApiHandler" {

	property name="proceedingService" inject="ProceedingService@calendar";

	variables.permissions = {
		"index"  : "proceedings.view",
		"show"   : "proceedings.view",
		"create" : "proceedings.manage",
		"update" : "proceedings.manage"
	};

	function index( event, rc, prc ){
		if ( !structKeyExists( rc, "matterId" ) || !isSimpleValue( rc.matterId ) || !reFind( "^[0-9]{1,18}$", rc.matterId ) ) {
			return fail( event, 422, "invalid", "[matterId] is required.", { "matterId" : "This field is required." } );
		}

		try {
			return respond( event = event, data = proceedingService.listForMatter( prc.currentFirm.getId(), currentUser( prc ), val( rc.matterId ) ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}
	}

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such proceeding." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId", "title", "courtName" ] ) ) {
			return;
		}

		try {
			var created = proceedingService.create( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "proceeding", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such proceeding." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = proceedingService.update( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "proceeding", before.id, before, after );

		return respond( event = event, data = after );
	}

	private struct function currentUser( prc ){
		// What else this user may see, for the parts of the answer that belong to another permission.
		return {
			"id"   : prc.currentUser.getId(),
			"name" : prc.currentUser.getName(),
			"calendarView" : authorization.can( prc.currentUser, "calendar.view", prc.currentFirm.getId() )
		};
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return proceedingService.get( prc.currentFirm.getId(), currentUser( prc ), val( rc.id ) );
	}

}
