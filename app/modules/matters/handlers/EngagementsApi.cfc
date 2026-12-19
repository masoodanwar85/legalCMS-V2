/**
 * Engagements: what the firm was engaged to do, and each client's acceptance.
 *
 *     GET   /api/v1/engagements?matterId=     matters.view
 *     GET   /api/v1/engagements/:id           matters.view
 *     POST  /api/v1/engagements               matters.manage  { matterIds, title, scope, exclusions?, replacesEngagementId? }
 *     PATCH /api/v1/engagements/:id           matters.manage  { matterIds?, title?, scope?, exclusions?, version? }  a draft only
 *     POST  /api/v1/engagements/:id/accept    matters.manage  { clientId, acceptedOn, acceptanceMethod, acceptedByName?,
 *                                                              authorityNote?, evidenceNote?, version }
 *     POST  /api/v1/engagements/:id/finish    matters.manage  { reason, endedOn?, version }
 *
 * An engagement covering a matter hidden from the caller is a 404.
 */
component extends="core.models.api.ApiHandler" {

	property name="engagementService" inject="EngagementService@matters";

	variables.permissions = {
		"index" : "matters.view",
		"show" : "matters.view",
		"create" : "matters.manage",
		"update" : "matters.manage",
		"accept" : "matters.manage",
		"finish" : "matters.manage"
	};

	function index( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId" ] ) ) {
			return;
		}

		try {
			var found = engagementService.list( prc.currentFirm.getId(), currentUser( prc ), val( rc.matterId ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		return respond( event = event, data = found );
	}

	function show( event, rc, prc ){
		var found = engagementService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such engagement." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterIds", "title", "scope" ] ) ) {
			return;
		}

		try {
			var created = engagementService.create( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "engagement", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		return change(
			event,
			rc,
			prc,
			( before ) => engagementService.update( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			false
		);
	}

	function accept( event, rc, prc ){
		return change(
			event,
			rc,
			prc,
			function( before ){
				var firmId = prc.currentFirm.getId();
				var old    = engagementService.replacedBy( firmId, before.id );
				var after  = engagementService.accept( firmId, currentUser( prc ), before.id, before.version, rc );
				var latest = engagementService.replacedBy( firmId, before.id );

				if ( !old.isEmpty() && old.version != latest.version ) {
					recordChange( prc, "update", "engagement", old.id, old, latest );
				}

				return after;
			}
		);
	}

	function finish( event, rc, prc ){
		return change(
			event,
			rc,
			prc,
			( before ) => engagementService.end( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc )
		);
	}

	/* ----------------------------------------------------------- internals */

	/**
	 * Run a change to an existing record: 404 when it is hidden or missing,
	 * 422 with no version where one is needed, 409 when it is stale, then the
	 * change and the change log.
	 */
	private function change( event, rc, prc, required any work, boolean versionRequired = true ){
		var before = engagementService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such engagement." );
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
			return failFromException( event, e );
		}

		recordChange( prc, "update", "engagement", after.id, before, after );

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
