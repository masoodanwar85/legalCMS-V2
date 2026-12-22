/**
 * What was said on a matter: emails, phone calls and file notes.
 *
 *     GET  /api/v1/communications?matterId=[&kind=&q=&page=]   communications.view     newest first, with an excerpt
 *     GET  /api/v1/communications/:id                          communications.view     with its full text
 *     POST /api/v1/communications                              communications.manage   { matterId, kind, direction?, occurredAt,
 *                                                                                        subject, body, durationMinutes?,
 *                                                                                        participants?, correctsId? }
 *     POST /api/v1/communications/:id/attach                   communications.manage   multipart: file
 *     POST /api/v1/communications/:id/withdraw                 communications.manage   { reason }: your own; any with communications.withdraw
 *
 * `occurredAt` is typed in the firm's own time (`yyyy-mm-dd HH:mm`). Entries
 * are never edited or deleted. An email file goes to /communication-emails.
 */
component extends="communications.models.CommunicationsApiHandler" {

	variables.permissions = {
		"index"    : "communications.view",
		"show"     : "communications.view",
		"create"   : "communications.manage",
		"attach"   : "communications.manage",
		"withdraw" : "communications.manage"
	};

	function index( event, rc, prc ){
		if ( !structKeyExists( rc, "matterId" ) || !isSimpleValue( rc.matterId ) || !reFind( "^[0-9]{1,18}$", rc.matterId ) ) {
			return fail( event, 422, "invalid", "[matterId] is required.", { "matterId" : "This field is required." } );
		}

		var firmId = prc.currentFirm.getId();
		var viewer = viewerOf( prc );

		try {
			var page = readPage( rc, communicationService.count( firmId, viewer, val( rc.matterId ), rc ) );

			return respondPaged( event, communicationService.list( firmId, viewer, val( rc.matterId ), rc, page.perPage, page.offset ), page );
		} catch ( any e ) {
			return failFromException( event, e );
		}
	}

	function show( event, rc, prc ){
		var found = communicationService.get( prc.currentFirm.getId(), viewerOf( prc ), idOf( rc ) );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such entry." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId", "kind", "occurredAt", "subject", "body" ] ) ) {
			return;
		}

		try {
			var made = communicationService.record( prc.currentFirm.getId(), viewerOf( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "communication", made.id, {}, logged( made ) );

		return respond( event = event, data = made, statusCode = 201 );
	}

	function attach( event, rc, prc ){
		var before = communicationService.get( prc.currentFirm.getId(), viewerOf( prc ), idOf( rc ) );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such entry." );
		}

		var staged = stageUpload();

		if ( structKeyExists( staged, "problem" ) ) {
			return fail( event, 422, "invalid", staged.problem, { "file" : staged.problem } );
		}

		try {
			var after = communicationService.attach( prc.currentFirm.getId(), viewerOf( prc ), before.id, staged );
		} catch ( any e ) {
			return failFromException( event, e );
		} finally {
			fileStore.removeStaging( staged.folder );
		}

		recordChange( prc, "update", "communication", before.id, logged( before ), logged( after ) );

		return respond( event = event, data = after, statusCode = 201 );
	}

	function withdraw( event, rc, prc ){
		var before = communicationService.get( prc.currentFirm.getId(), viewerOf( prc ), idOf( rc ) );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such entry." );
		}

		if ( refuseMissing( event, rc, [ "reason" ] ) ) {
			return;
		}

		try {
			var after = communicationService.withdraw( prc.currentFirm.getId(), viewerOf( prc ), before.id, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "communication", before.id, logged( before ), logged( after ) );

		return respond( event = event, data = after );
	}

}
