/**
 * Relationships between the firm's contacts.
 *
 *     GET    /api/v1/contact-relationships?contactId=   contacts.view   both directions
 *     GET    /api/v1/contact-relationships/:id          contacts.view
 *     POST   /api/v1/contact-relationships              contacts.manage { contactId, relatedContactId, relationship, description? }
 *     DELETE /api/v1/contact-relationships/:id          contacts.manage
 *
 * There is no update: a relationship is recorded or removed.
 */
component extends="core.models.api.ApiHandler" {

	property name="contactService" inject="ContactService@clients";

	variables.permissions = {
		"index"  : "contacts.view",
		"show"   : "contacts.view",
		"create" : "contacts.manage",
		"remove" : "contacts.manage"
	};

	function index( event, rc, prc ){
		if ( !structKeyExists( rc, "contactId" ) || !isSimpleValue( rc.contactId ) || !reFind( "^[0-9]+$", rc.contactId ) ) {
			return fail( event, 422, "invalid", "[contactId] is required.", { "contactId" : "This field is required." } );
		}

		return respond(
			event = event,
			data  = contactService.listRelationships( prc.currentFirm.getId(), val( rc.contactId ) )
		);
	}

	function show( event, rc, prc ){
		var relationship = findInFirm( rc, prc );

		if ( relationship.isEmpty() ) {
			return fail( event, 404, "not_found", "No such relationship." );
		}

		return respond( event = event, data = relationship );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "contactId", "relatedContactId", "relationship" ] ) ) {
			return;
		}

		try {
			var created = contactService.createRelationship( prc.currentFirm.getId(), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "contact_relationship", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function remove( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such relationship." );
		}

		try {
			contactService.deleteRelationship( prc.currentFirm.getId(), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "contact_relationship", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return contactService.getRelationship( prc.currentFirm.getId(), val( rc.id ) );
	}

}
