/**
 * Closing a matter: the checks, the notes on them, and the history.
 *
 *     GET  /api/v1/matter-closures?matterId=      matters.view    { current, cycles }
 *     POST /api/v1/matter-closures                matters.manage  { matterId, outcome }   runs the checks
 *     POST /api/v1/matter-closures/:id/recheck    matters.manage
 *     POST /api/v1/matter-closures/:id/explain    matters.manage  { checkKey, note, version }
 *     POST /api/v1/matter-closures/:id/cancel     matters.manage  { reason }
 *     POST /api/v1/matter-closures/:id/close      matters.close   { version }
 *
 * Reopening is POST /api/v1/matters/:id/reopen.
 */
component extends="core.models.api.ApiHandler" {

	property name="closureService" inject="ClosureService@matters";

	variables.permissions = {
		"index" : "matters.view",
		"create" : "matters.manage",
		"recheck" : "matters.manage",
		"explain" : "matters.manage",
		"cancel" : "matters.manage",
		"close" : "matters.close"
	};

	function index( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId" ] ) ) {
			return;
		}

		try {
			var found = closureService.forMatter( prc.currentFirm.getId(), currentUser( prc ), val( rc.matterId ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId", "outcome" ] ) ) {
			return;
		}

		try {
			var created = closureService.start( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "matter_closure", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function recheck( event, rc, prc ){
		return change(
			event,
			rc,
			prc,
			( before ) => closureService.recheck( prc.currentFirm.getId(), currentUser( prc ), before.id ),
			false
		);
	}

	function explain( event, rc, prc ){
		return change(
			event,
			rc,
			prc,
			( before ) => closureService.explain( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc )
		);
	}

	function cancel( event, rc, prc ){
		return change(
			event,
			rc,
			prc,
			( before ) => closureService.cancel( prc.currentFirm.getId(), currentUser( prc ), before.id, rc ),
			false
		);
	}

	function close( event, rc, prc ){
		return change(
			event,
			rc,
			prc,
			( before ) => closureService.close( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version )
		);
	}

	/* ----------------------------------------------------------- internals */

	/**
	 * Run a change to an existing record: 404 when it is hidden or missing,
	 * 422 with no version where one is needed, 409 when it is stale, then the
	 * change and the change log.
	 */
	private function change( event, rc, prc, required any work, boolean versionRequired = true ){
		var before = closureService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such closing." );
		}

		if ( arguments.versionRequired && refuseMissing( event, rc, [ "version" ] ) ) {
			return;
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = arguments.work( before );
		} catch ( any e ) {
			// A refused closing still saved new findings and dropped the notes on the old ones.
			if ( e.type == "Matters.InvalidClosure" && e.extendedInfo == "checks" ) {
				recordChange(
					prc,
					"update",
					"matter_closure",
					before.id,
					before,
					closureService.get( prc.currentFirm.getId(), currentUser( prc ), before.id )
				);
			}

			return failFromException( event, e );
		}

		recordChange( prc, "update", "matter_closure", after.id, before, after );

		return respond( event = event, data = after );
	}

	/** The route's id, or 0 when it is not a whole number. */
	private numeric function routeId( rc ){
		return structKeyExists( rc, "id" ) && reFind( "^[0-9]{1,18}$", rc.id ) ? val( rc.id ) : 0;
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

}
