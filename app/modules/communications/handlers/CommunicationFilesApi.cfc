/**
 * The files of an email, call or file note.
 *
 *     GET  /api/v1/communication-files/:id            communications.view   the file's bytes, always as an attachment
 *     POST /api/v1/communication-files/:id/document   documents.manage      { title?, kind?, category? }: save it as a document of the matter
 *
 * `:id` comes from an entry's `files[]`. Another firm's file, one behind a
 * wall, and one on an entry withdrawn from the caller's view all answer 404.
 */
component extends="communications.models.CommunicationsApiHandler" {

	variables.permissions = {
		"show"           : "communications.view",
		"saveAsDocument" : "documents.manage"
	};

	function show( event, rc, prc ){
		try {
			var file = communicationService.openFile( prc.currentFirm.getId(), viewerOf( prc ), idOf( rc ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		if ( file.isEmpty() ) {
			return fail( event, 404, "not_found", "No such file." );
		}

		return sendAttachment( event, file );
	}

	function saveAsDocument( event, rc, prc ){
		// It makes a document out of something only this permission lets them read.
		if ( !authorization.can( prc.currentUser, "communications.view", prc.currentFirm.getId() ) ) {
			return fail( event, 403, "forbidden", "Your token does not carry the [communications.view] permission." );
		}

		try {
			var saved = communicationService.saveAsDocument( prc.currentFirm.getId(), viewerOf( prc ), idOf( rc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "document", saved.document.id, {}, saved.document );
		recordChange( prc, "update", "communication", saved.entryAfter.id, logged( saved.entryBefore ), logged( saved.entryAfter ) );

		return respond( event = event, data = saved.document, statusCode = 201 );
	}

}
