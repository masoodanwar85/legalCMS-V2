/**
 * The firm's clients.
 *
 *     GET   /api/v1/clients[?q=&status=&page=]  clients.view
 *     GET   /api/v1/clients/:id                 clients.view
 *     POST  /api/v1/clients                     clients.manage  { contactId, clientNumber?, openedOn?, notes? }
 *     PATCH /api/v1/clients/:id                 clients.manage  { status?, openedOn?, closedOn?, notes?, version? }
 *
 * No delete: a former client is kept for conflict checks.
 */
component extends="core.models.api.ApiHandler" {

	property name="clientService" inject="ClientService@clients";

	variables.permissions = {
		"index"  : "clients.view",
		"show"   : "clients.view",
		"create" : "clients.manage",
		"update" : "clients.manage"
	};

	function index( event, rc, prc ){
		var firmId = prc.currentFirm.getId();
		var page   = readPage( rc, clientService.count( firmId, rc ) );

		return respondPaged( event, clientService.list( firmId, rc, page.perPage, page.offset ), page );
	}

	function show( event, rc, prc ){
		// Not `client`: that is a ColdFusion scope name.
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such client." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "contactId" ] ) ) {
			return;
		}

		try {
			var created = clientService.create( prc.currentFirm.getId(), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "client", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such client." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = clientService.update( prc.currentFirm.getId(), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "client", after.id, before, after );

		return respond( event = event, data = after );
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return clientService.get( prc.currentFirm.getId(), val( rc.id ) );
	}

}
