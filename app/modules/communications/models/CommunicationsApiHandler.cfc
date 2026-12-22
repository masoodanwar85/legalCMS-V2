/** What the communications handlers share: who is asking, and what goes in the change log. */
component extends="documents.models.UploadApiHandler" {

	property name="communicationService" inject="CommunicationService@communications";

	private struct function viewerOf( prc ){
		return {
			"id"             : prc.currentUser.getId(),
			"name"           : prc.currentUser.getName(),
			"zone"           : prc.currentFirm.getTimezone(),
			"readsWithdrawn" : authorization.can( prc.currentUser, "communications.withdraw", prc.currentFirm.getId() )
		};
	}

	/**
	 * An entry without its text. The entry itself is never edited or deleted,
	 * so a second copy of what may be a long email adds nothing.
	 */
	private struct function logged( required struct entry ){
		var kept = duplicate( arguments.entry );

		structDelete( kept, "body" );

		return kept;
	}

	private numeric function idOf( rc ){
		return structKeyExists( rc, "id" ) && isSimpleValue( rc.id ) && reFind( "^[0-9]{1,18}$", rc.id ) ? val( rc.id ) : 0;
	}

}
