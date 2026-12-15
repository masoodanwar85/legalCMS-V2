/**
 * The shared REST actions for practice areas, matter types and subtypes. A
 * subclass in `handlers/` sets the kind, its parent filter and permissions:
 *
 *     GET    /api/v1/<resource>[?<parent>=:id]  setup.view
 *     GET    /api/v1/<resource>/:id             setup.view
 *     POST   /api/v1/<resource>                 setup.manage
 *     PATCH  /api/v1/<resource>/:id             setup.manage   { ..., version? }
 *     DELETE /api/v1/<resource>/:id             setup.manage   409 while in use
 *
 * Lists are short (tens of rows), so they are not paged.
 */
component extends="core.models.api.ApiHandler" {

	property name="setup" inject="SetupService@setup";

	variables.kind         = "";
	variables.resourceType = "";
	// The query parameter that narrows the list to one parent, if any.
	variables.parentParam  = "";

	variables.permissions = {
		"index"  : "setup.view",
		"show"   : "setup.view",
		"create" : "setup.manage",
		"update" : "setup.manage",
		"remove" : "setup.manage"
	};

	function index( event, rc, prc ){
		var parentId = 0;

		if ( len( variables.parentParam ) && structKeyExists( rc, variables.parentParam ) ) {
			if ( !isSimpleValue( rc[ variables.parentParam ] ) || !reFind( "^[0-9]+$", rc[ variables.parentParam ] ) ) {
				var fields = {};
				fields[ variables.parentParam ] = "Must be a number.";
				return fail( event, 422, "invalid", "[#variables.parentParam#] must be a number.", fields );
			}
			parentId = val( rc[ variables.parentParam ] );
		}

		return respond(
			event = event,
			data  = setup.list( kind = variables.kind, firmId = prc.currentFirm.getId(), parentId = parentId )
		);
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
			var created = setup.create( variables.kind, prc.currentFirm.getId(), rc );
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
			var after = setup.update( variables.kind, prc.currentFirm.getId(), before.id, before.version, rc );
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
			setup.delete( variables.kind, prc.currentFirm.getId(), before.id );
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

		return setup.get( variables.kind, prc.currentFirm.getId(), val( rc.id ) );
	}

}
