/**
 * Enquiries: prospective work, through the conflict check, to clients.
 *
 *     GET   /api/v1/enquiries[?q=&status=&page=]   intake.view
 *     GET   /api/v1/enquiries/:id                  intake.view    with parties, consultations, checks, clearance
 *     POST  /api/v1/enquiries                      intake.manage  { parties[], receivedAt?, source?, summary?, ... }
 *     PATCH /api/v1/enquiries/:id                  intake.manage  { ...any of those, version? }
 *     POST  /api/v1/enquiries/:id/check            intake.manage  run a conflict check on the current parties
 *     POST  /api/v1/enquiries/:id/link             intake.manage  { partyId, contactId, version? }  this party is that contact (0 undoes it)
 *     POST  /api/v1/enquiries/:id/accept           intake.manage  { version? }  needs clearance
 *     POST  /api/v1/enquiries/:id/decline          intake.manage  { outcomeReason, version? }
 *     POST  /api/v1/enquiries/:id/withdraw         intake.manage  { outcomeReason?, version? }
 *     POST  /api/v1/enquiries/:id/convert          intake.manage  contacts and clients for the prospective clients
 *
 * No delete: a declined enquiry is still evidence for later conflict checks.
 */
component extends="core.models.api.ApiHandler" {

	property name="intakeService"   inject="IntakeService@clients";
	property name="conflictService" inject="ConflictService@clients";

	variables.permissions = {
		"index"    : "intake.view",
		"show"     : "intake.view",
		"create"   : "intake.manage",
		"update"   : "intake.manage",
		"check"    : "intake.manage",
		"link"     : "intake.manage",
		"accept"   : "intake.manage",
		"decline"  : "intake.manage",
		"withdraw" : "intake.manage",
		"convert"  : "intake.manage"
	};

	function index( event, rc, prc ){
		var firmId = prc.currentFirm.getId();
		var page   = readPage( rc, intakeService.count( firmId, rc ) );

		return respondPaged( event, intakeService.list( firmId, rc, page.perPage, page.offset ), page );
	}

	function show( event, rc, prc ){
		var enquiry = findInFirm( rc, prc );

		if ( enquiry.isEmpty() ) {
			return fail( event, 404, "not_found", "No such enquiry." );
		}

		return respond( event = event, data = enquiry );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "parties" ] ) ) {
			return;
		}

		try {
			var created = intakeService.create( prc.currentFirm.getId(), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "enquiry", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such enquiry." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = intakeService.update( prc.currentFirm.getId(), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "enquiry", after.id, before, after );

		return respond( event = event, data = after );
	}

	/** Run a conflict check. Answers with the new check. */
	function check( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such enquiry." );
		}

		try {
			var created = conflictService.run( prc.currentFirm.getId(), before.id, currentUser( prc ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "conflict_check", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	/** Say a prospective client is a contact the check found, or undo that. */
	function link( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such enquiry." );
		}

		if ( refuseMissing( event, rc, [ "partyId", "contactId" ] ) || refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = intakeService.linkParty( prc.currentFirm.getId(), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "enquiry", after.id, before, after );

		return respond( event = event, data = after );
	}

	function accept( event, rc, prc ){
		transition( event, rc, prc, "accept" );
	}

	function decline( event, rc, prc ){
		transition( event, rc, prc, "declined" );
	}

	function withdraw( event, rc, prc ){
		transition( event, rc, prc, "withdrawn" );
	}

	function convert( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such enquiry." );
		}

		try {
			var after = intakeService.convert( prc.currentFirm.getId(), before.id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		if ( before.status != after.status ) {
			recordChange( prc, "update", "enquiry", after.id, before, after );
		}

		return respond( event = event, data = after );
	}

	/* ----------------------------------------------------------- internals */

	private function transition( event, rc, prc, required string to ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such enquiry." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		var after = {};

		try {
			if ( arguments.to == "accept" ) {
				after = intakeService.accept( prc.currentFirm.getId(), before.id, before.version );
			} else {
				after = intakeService.close(
					prc.currentFirm.getId(),
					before.id,
					before.version,
					arguments.to,
					structKeyExists( rc, "outcomeReason" ) ? rc.outcomeReason : ""
				);
			}
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "enquiry", after.id, before, after );

		return respond( event = event, data = after );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return intakeService.get( prc.currentFirm.getId(), val( rc.id ) );
	}

}
