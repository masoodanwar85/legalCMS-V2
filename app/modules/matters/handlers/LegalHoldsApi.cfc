/**
 * Legal holds. A matter's holds are read with GET /api/v1/matter-records/:matterId.
 *
 *     POST /api/v1/legal-holds               matters.manage  { matterId, reason }
 *     POST /api/v1/legal-holds/:id/release   matters.holds   { reason, version }
 */
component extends="core.models.api.ApiHandler" {

	property name="holdService" inject="LegalHoldService@matters";

	variables.permissions = { "create" : "matters.manage", "release" : "matters.holds" };

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId", "reason" ] ) ) {
			return;
		}

		try {
			var created = holdService.place( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "legal_hold", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function release( event, rc, prc ){
		var id     = reFind( "^[0-9]{1,18}$", rc.id ) ? val( rc.id ) : 0;
		var before = holdService.get( prc.currentFirm.getId(), currentUser( prc ), id );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such legal hold." );
		}

		if ( refuseMissing( event, rc, [ "reason", "version" ] ) || refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = holdService.release( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "legal_hold", after.id, before, after );

		return respond( event = event, data = after );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

}
