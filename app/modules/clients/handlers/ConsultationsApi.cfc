/**
 * Consultations held about an enquiry. Listed with the enquiry.
 *
 *     GET    /api/v1/consultations/:id   intake.view
 *     POST   /api/v1/consultations       intake.manage  { enquiryId, heldAt, durationMinutes?, staffId?, notes? }
 *     PATCH  /api/v1/consultations/:id   intake.manage  { heldAt?, durationMinutes?, staffId?, notes?, version? }
 *     DELETE /api/v1/consultations/:id   intake.manage
 */
component extends="core.models.api.ApiHandler" {

	property name="intakeService" inject="IntakeService@clients";

	variables.permissions = {
		"show"   : "intake.view",
		"create" : "intake.manage",
		"update" : "intake.manage",
		"remove" : "intake.manage"
	};

	function show( event, rc, prc ){
		var consultation = findInFirm( rc, prc );

		if ( consultation.isEmpty() ) {
			return fail( event, 404, "not_found", "No such consultation." );
		}

		return respond( event = event, data = consultation );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "enquiryId", "heldAt" ] ) ) {
			return;
		}

		try {
			var created = intakeService.addConsultation( prc.currentFirm.getId(), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "consultation", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such consultation." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = intakeService.updateConsultation( prc.currentFirm.getId(), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "consultation", after.id, before, after );

		return respond( event = event, data = after );
	}

	function remove( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such consultation." );
		}

		try {
			intakeService.deleteConsultation( prc.currentFirm.getId(), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "consultation", before.id, before, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return intakeService.getConsultation( prc.currentFirm.getId(), val( rc.id ) );
	}

}
