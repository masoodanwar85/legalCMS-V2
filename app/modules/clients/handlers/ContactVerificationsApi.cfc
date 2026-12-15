/**
 * Verification of identity records for contacts. Insert-only: a mistake is
 * answered by recording a new verification.
 *
 *     GET  /api/v1/contact-verifications?contactId=   identity.view
 *     GET  /api/v1/contact-verifications/:id          identity.view
 *     POST /api/v1/contact-verifications              identity.manage
 *          { contactId, verifiedOn, verificationMethod, outcome, standard?, provider?,
 *            staffId?, reviewOn?, notes?, documents?: [ { documentType, issuer?, numberLast4?, expiresOn? } ] }
 */
component extends="core.models.api.ApiHandler" {

	property name="identityService" inject="IdentityService@clients";

	variables.permissions = {
		"index"  : "identity.view",
		"show"   : "identity.view",
		"create" : "identity.manage"
	};

	function index( event, rc, prc ){
		if ( !structKeyExists( rc, "contactId" ) || !isSimpleValue( rc.contactId ) || !reFind( "^[0-9]+$", rc.contactId ) ) {
			return fail( event, 422, "invalid", "[contactId] is required.", { "contactId" : "This field is required." } );
		}

		return respond(
			event = event,
			data  = identityService.listVerifications( prc.currentFirm.getId(), val( rc.contactId ) )
		);
	}

	function show( event, rc, prc ){
		var verification = findInFirm( rc, prc );

		if ( verification.isEmpty() ) {
			return fail( event, 404, "not_found", "No such verification." );
		}

		return respond( event = event, data = verification );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "contactId", "verifiedOn", "verificationMethod", "outcome" ] ) ) {
			return;
		}

		try {
			var created = identityService.createVerification(
				prc.currentFirm.getId(),
				rc,
				{ "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() }
			);
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "contact_verification", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return identityService.getVerification( prc.currentFirm.getId(), val( rc.id ) );
	}

}
