/**
 * Who may instruct the firm for an organisation.
 *
 *     GET    /api/v1/contact-authorities?contactId=   identity.view    either side
 *     GET    /api/v1/contact-authorities/:id          identity.view
 *     POST   /api/v1/contact-authorities              identity.manage
 *            { organisationContactId, personContactId, authorityType, evidence?, validFrom?, validTo? }
 *     DELETE /api/v1/contact-authorities/:id          identity.manage
 */
component extends="core.models.api.ApiHandler" {

	property name="identityService" inject="IdentityService@clients";

	variables.permissions = {
		"index"  : "identity.view",
		"show"   : "identity.view",
		"create" : "identity.manage",
		"remove" : "identity.manage"
	};

	function index( event, rc, prc ){
		if ( !structKeyExists( rc, "contactId" ) || !isSimpleValue( rc.contactId ) || !reFind( "^[0-9]+$", rc.contactId ) ) {
			return fail( event, 422, "invalid", "[contactId] is required.", { "contactId" : "This field is required." } );
		}

		return respond(
			event = event,
			data  = identityService.listAuthorities( prc.currentFirm.getId(), val( rc.contactId ) )
		);
	}

	function show( event, rc, prc ){
		var authority = findInFirm( rc, prc );

		if ( authority.isEmpty() ) {
			return fail( event, 404, "not_found", "No such authority." );
		}

		return respond( event = event, data = authority );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "organisationContactId", "personContactId", "authorityType" ] ) ) {
			return;
		}

		try {
			var created = identityService.createAuthority( prc.currentFirm.getId(), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "contact_authority", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function remove( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such authority." );
		}

		try {
			identityService.deleteAuthority( prc.currentFirm.getId(), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "contact_authority", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return identityService.getAuthority( prc.currentFirm.getId(), val( rc.id ) );
	}

}
