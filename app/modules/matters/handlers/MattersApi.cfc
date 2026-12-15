/**
 * Matters.
 *
 *     GET   /api/v1/matters[?q=&status=&clientId=&staffId=&page=]  matters.view
 *     GET   /api/v1/matters/:id                                     matters.view    the whole matter
 *     POST  /api/v1/matters                                         matters.manage  { enquiryId, title, ... }
 *     PATCH /api/v1/matters/:id                                     matters.manage  { title?, status?, stageId?, parentMatterId?, customFields?, ..., version? }
 *     POST  /api/v1/matters/:id/restrict                            matters.walls   { version? }
 *     POST  /api/v1/matters/:id/unrestrict                          matters.walls   { version? }
 *
 * A matter behind a wall answers 404 to the walled-out user, as if it did
 * not exist. No delete: a matter is closed, never removed.
 */
component extends="core.models.api.ApiHandler" {

	property name="matterService" inject="MatterService@matters";
	property name="walls"         inject="MatterAccessService@matters";

	variables.permissions = {
		"index"      : "matters.view",
		"show"       : "matters.view",
		"create"     : "matters.manage",
		"update"     : "matters.manage",
		"restrict"   : "matters.walls",
		"unrestrict" : "matters.walls"
	};

	function index( event, rc, prc ){
		var firmId = prc.currentFirm.getId();
		var viewer = currentUser( prc );
		var page   = readPage( rc, matterService.count( firmId, viewer, rc ) );

		return respondPaged( event, matterService.list( firmId, viewer, rc, page.perPage, page.offset ), page );
	}

	function show( event, rc, prc ){
		var matter = findInFirm( rc, prc );

		if ( matter.isEmpty() ) {
			return fail( event, 404, "not_found", "No such matter." );
		}

		return respond( event = event, data = matter );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "enquiryId", "title" ] ) ) {
			return;
		}

		var firmId = prc.currentFirm.getId();

		try {
			var created = matterService.open(
				firmId,
				currentUser( prc ),
				rc,
				authorization.can( prc.currentUser, "matters.walls", firmId )
			);
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "matter", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such matter." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = matterService.update( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "matter", after.id, before, after );

		return respond( event = event, data = after );
	}

	function restrict( event, rc, prc ){
		changeRestriction( event, rc, prc, true );
	}

	function unrestrict( event, rc, prc ){
		changeRestriction( event, rc, prc, false );
	}

	/* ----------------------------------------------------------- internals */

	private function changeRestriction( event, rc, prc, required boolean restricted ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such matter." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			walls.setRestricted( prc.currentFirm.getId(), currentUser( prc ), before.id, arguments.restricted, before.version );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		var after = findInFirm( rc, prc );

		recordChange( prc, "update", "matter", before.id, before, after );

		return respond( event = event, data = after );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return matterService.get( prc.currentFirm.getId(), currentUser( prc ), val( rc.id ) );
	}

}
