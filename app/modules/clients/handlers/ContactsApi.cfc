/**
 * The firm's contacts.
 *
 *     GET    /api/v1/contacts[?q=&kind=&status=&page=]  contacts.view
 *     GET    /api/v1/contacts/:id                       contacts.view
 *     POST   /api/v1/contacts                           contacts.manage
 *     PATCH  /api/v1/contacts/:id                       contacts.manage   { ..., version? }
 *     DELETE /api/v1/contacts/:id                       contacts.delete   409 if a client
 *
 * A contact is sent as `{ kind, individual: {...} }` or
 * `{ kind, organisation: {...} }`, with optional `status`, `notes`, and the
 * lists `addresses`, `emails`, `phones` and `aliases`. See ContactService.
 */
component extends="core.models.api.ApiHandler" {

	property name="contactService" inject="ContactService@clients";

	variables.permissions = {
		"index"  : "contacts.view",
		"show"   : "contacts.view",
		"create" : "contacts.manage",
		"update" : "contacts.manage",
		"remove" : "contacts.delete"
	};

	function index( event, rc, prc ){
		var firmId = prc.currentFirm.getId();
		var page   = readPage( rc, contactService.count( firmId, rc ) );

		return respondPaged( event, contactService.list( firmId, rc, page.perPage, page.offset ), page );
	}

	function show( event, rc, prc ){
		var contact = findInFirm( rc, prc );

		if ( contact.isEmpty() ) {
			return fail( event, 404, "not_found", "No such contact." );
		}

		return respond( event = event, data = contact );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "kind" ] ) ) {
			return;
		}

		try {
			var created = contactService.create( prc.currentFirm.getId(), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "contact", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such contact." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = contactService.update( prc.currentFirm.getId(), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "contact", after.id, before, after );

		return respond( event = event, data = after );
	}

	function remove( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such contact." );
		}

		try {
			contactService.delete( prc.currentFirm.getId(), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "contact", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	/**
	 * The contact named by `:id` in this firm, or an empty struct. Another
	 * firm's id is empty too, so the answer is the same 404.
	 */
	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return contactService.get( prc.currentFirm.getId(), val( rc.id ) );
	}

}
