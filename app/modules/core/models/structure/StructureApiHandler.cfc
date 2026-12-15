/**
 * The shared REST actions for the firm's reference lists: offices, departments,
 * job titles. A subclass in `handlers/` sets the kind and its permissions:
 *
 *     variables.kind         = "office";
 *     variables.resourceType = "office";   // in the change log
 *     variables.permissions  = { "index" : "firm.view", ... };
 *
 *     GET    /api/v1/<resource>        firm.view
 *     GET    /api/v1/<resource>/:id    firm.view
 *     POST   /api/v1/<resource>        firm.structure.manage
 *     PATCH  /api/v1/<resource>/:id    firm.structure.manage   { ..., version? }
 *     DELETE /api/v1/<resource>/:id    firm.structure.manage   409 while in use
 *
 * Lists are short (a firm has a handful of offices), so they are not paged.
 */
component extends="core.models.api.ApiHandler" {

	property name="structure" inject="FirmStructureService@core";

	variables.kind         = "";
	variables.resourceType = "";

	function index( event, rc, prc ){
		return respond( event = event, data = structure.list( variables.kind, prc.currentFirm.getId() ) );
	}

	function show( event, rc, prc ){
		var record = findInFirm( rc, prc );

		if ( record.isEmpty() ) {
			return fail( event, 404, "not_found", "Not found." );
		}

		return respond( event = event, data = record );
	}

	function create( event, rc, prc ){
		try {
			var created = structure.create( variables.kind, prc.currentFirm.getId(), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", variables.resourceType, created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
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
			var after = structure.update( variables.kind, prc.currentFirm.getId(), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", variables.resourceType, after.id, before, after );

		return respond( event = event, data = after );
	}

	function remove( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "Not found." );
		}

		try {
			structure.delete( variables.kind, prc.currentFirm.getId(), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", variables.resourceType, before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	/**
	 * The record named by `:id` in this firm, or an empty struct. Another
	 * firm's id is empty too, so the answer is the same 404.
	 */
	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return structure.get( variables.kind, prc.currentFirm.getId(), val( rc.id ) );
	}

}
