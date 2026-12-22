/**
 * Saving an email on a matter from its file.
 *
 *     POST /api/v1/communication-emails   communications.manage   multipart: file (.eml, or .msg from Outlook), matterId, direction?
 *
 * Answers the entry as /communications/:id does. The same email twice on one
 * matter answers 409.
 */
component extends="communications.models.CommunicationsApiHandler" {

	variables.permissions = { "create" : "communications.manage" };

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId" ] ) ) {
			return;
		}

		var staged = stageUpload();

		if ( structKeyExists( staged, "problem" ) ) {
			return fail( event, 422, "invalid", staged.problem, { "file" : staged.problem } );
		}

		try {
			var made = communicationService.importEmail( prc.currentFirm.getId(), viewerOf( prc ), rc, staged );
		} catch ( any e ) {
			return failFromException( event, e );
		} finally {
			fileStore.removeStaging( staged.folder );
		}

		recordChange( prc, "create", "communication", made.id, {}, logged( made ) );

		return respond( event = event, data = made, statusCode = 201 );
	}

}
