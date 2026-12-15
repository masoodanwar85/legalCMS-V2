/**
 * How the firm's matter and client numbers are formed.
 *
 *     GET    /api/v1/number-sequences       setup.view
 *     GET    /api/v1/number-sequences/:id   setup.view
 *     PATCH  /api/v1/number-sequences/:id   setup.manage   { prefix?, padding?, nextValue?, version? }
 *
 * Every firm has the same set of sequences (created on first read), so there
 * is no create or delete. Numbers are issued by SetupService.nextNumber(),
 * called by the module that owns the record being numbered, never over HTTP.
 */
component extends="core.models.api.ApiHandler" {

	property name="setup" inject="SetupService@setup";

	variables.permissions = {
		"index"  : "setup.view",
		"show"   : "setup.view",
		"update" : "setup.manage"
	};

	function index( event, rc, prc ){
		return respond( event = event, data = setup.listSequences( prc.currentFirm.getId() ) );
	}

	function show( event, rc, prc ){
		var record = findInFirm( rc, prc );

		if ( record.isEmpty() ) {
			return fail( event, 404, "not_found", "Not found." );
		}

		return respond( event = event, data = record );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "Not found." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = setup.updateSequence( prc.currentFirm.getId(), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "number_sequence", after.id, before, after );

		return respond( event = event, data = after );
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return setup.getSequence( prc.currentFirm.getId(), val( rc.id ) );
	}

}
