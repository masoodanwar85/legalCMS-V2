/**
 * Practising certificates, one row per certificate period.
 *
 *     GET   /api/v1/practising-certificates?staffId=  staff.view
 *     GET   /api/v1/practising-certificates/:id       staff.view
 *     POST  /api/v1/practising-certificates           staff.update
 *     PATCH /api/v1/practising-certificates/:id       staff.update  { ..., version? }
 *
 * Body fields: staffId (create only), jurisdiction, category,
 * certificateNumber, conditions, validFrom, validTo (yyyy-mm-dd).
 *
 * No delete: a renewal is a new row, and the old one is the record of who
 * held a certificate when.
 */
component extends="core.models.api.ApiHandler" {

	property name="staffService" inject="StaffService@core";

	variables.permissions = {
		"index"  : "staff.view",
		"show"   : "staff.view",
		"create" : "staff.update",
		"update" : "staff.update"
	};

	function index( event, rc, prc ){
		if ( !structKeyExists( rc, "staffId" ) || !isNumeric( rc.staffId ) ) {
			return fail( event, 422, "invalid", "[staffId] is required.", { "staffId" : "This field is required." } );
		}

		return respond(
			event = event,
			data  = staffService.listCertificates( prc.currentFirm.getId(), val( rc.staffId ) )
		);
	}

	function show( event, rc, prc ){
		var certificate = findInFirm( rc, prc );

		if ( certificate.isEmpty() ) {
			return fail( event, 404, "not_found", "No such practising certificate." );
		}

		return respond( event = event, data = certificate );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "staffId", "jurisdiction", "validFrom", "validTo" ] ) ) {
			return;
		}

		try {
			var created = staffService.createCertificate( prc.currentFirm.getId(), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "practising_certificate", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such practising certificate." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = staffService.updateCertificate( prc.currentFirm.getId(), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "practising_certificate", after.id, before, after );

		return respond( event = event, data = after );
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return staffService.getCertificate( prc.currentFirm.getId(), val( rc.id ) );
	}

}
