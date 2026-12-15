/**
 * Conflict checks. A check is run from its enquiry
 * (POST /api/v1/enquiries/:id/check); here it is read and decided.
 *
 *     GET  /api/v1/conflict-checks/:id          intake.view
 *     POST /api/v1/conflict-checks/:id/decide   conflicts.decide  { outcome, reasons }
 *     POST /api/v1/conflict-checks/:id/consent  intake.manage     { givenBy, givenOn, consentMethod, reference?, notes? }
 *
 * Deciding is a lawyer's call, so it has its own permission, which the
 * default staff role does not have. Decisions and consents are kept, never
 * edited: a later decision is added on top of the earlier one.
 *
 * The consent's method is sent as `consentMethod`: a request field called
 * `method` collides with the HTTP method in `rc`.
 */
component extends="core.models.api.ApiHandler" {

	property name="conflictService" inject="ConflictService@clients";

	variables.permissions = {
		"show"    : "intake.view",
		"decide"  : "conflicts.decide",
		"consent" : "intake.manage"
	};

	function show( event, rc, prc ){
		var check = findInFirm( rc, prc );

		if ( check.isEmpty() ) {
			return fail( event, 404, "not_found", "No such conflict check." );
		}

		return respond( event = event, data = check );
	}

	function decide( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such conflict check." );
		}

		if ( refuseMissing( event, rc, [ "outcome" ] ) ) {
			return;
		}

		try {
			var after = conflictService.decide( prc.currentFirm.getId(), before.id, rc, currentUser( prc ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "conflict_check", after.id, before, after );

		return respond( event = event, data = after );
	}

	function consent( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such conflict check." );
		}

		if ( refuseMissing( event, rc, [ "givenBy", "givenOn", "consentMethod" ] ) ) {
			return;
		}

		try {
			var after = conflictService.consent( prc.currentFirm.getId(), before.id, rc, currentUser( prc ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "conflict_check", after.id, before, after );

		return respond( event = event, data = after, statusCode = 201 );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return conflictService.get( prc.currentFirm.getId(), val( rc.id ) );
	}

}
