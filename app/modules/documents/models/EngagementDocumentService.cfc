/**
 * The signed engagement letter, or other evidence, behind a client's
 * acceptance of an engagement (plan B03).
 *
 * - **One exact version.** A later version of the document is not what the
 *   client signed, so the link does not move to it.
 * - The document must be on a matter the engagement covers, and both must be
 *   visible to the user.
 * - A wrong link can be taken off, but not while one of the engagement's
 *   matters is on a legal hold. The document itself is never touched.
 *
 * Here and not in the matters module, which does not know about documents.
 * Whether a letter is properly signed is the firm's judgement.
 */
component singleton {

	property name="links"           inject="EngagementDocumentRepository@documents";
	property name="documentService" inject="DocumentService@documents";
	property name="engagements"     inject="EngagementService@matters";
	property name="acceptances"     inject="EngagementAcceptanceRepository@matters";
	property name="holds"           inject="LegalHoldService@matters";
	property name="timeline"        inject="MatterEventRepository@matters";
	property name="reader"          inject="ValueReader@clients";

	variables.ERROR = "Documents.InvalidEvidence";

	/** Every link on the engagements of a matter that the user can see. */
	array function listForMatter( required numeric firmId, required struct user, required numeric matterId ){
		var ids = [];

		for ( var engagement in variables.engagements.list( arguments.firmId, arguments.user, arguments.matterId ) ) {
			for ( var acceptance in engagement.acceptances ) {
				ids.append( acceptance.id );
			}
		}

		return variables.links.forAcceptances( arguments.firmId, ids );
	}

	/** The link, or {} when there is none or its engagement is hidden. */
	struct function get( required numeric firmId, required struct user, required numeric id ){
		var record = arguments.id > 0 ? variables.links.findInFirm( arguments.firmId, arguments.id ) : {};

		if ( record.isEmpty() || engagementOf( arguments.firmId, arguments.user, record.acceptanceId ).isEmpty() ) {
			return {};
		}

		return variables.links.forAcceptances( arguments.firmId, [ record.acceptanceId ] ).filter( ( link ) => link.id == record.id )[ 1 ];
	}

	/** @input acceptanceId, documentId, documentVersionId? (the latest when not given) */
	struct function attach( required numeric firmId, required struct user, required struct input ){
		var acceptanceId = reader.readId( reader.valueOf( arguments.input, "acceptanceId" ), "acceptanceId", variables.ERROR );
		var documentId   = reader.readId( reader.valueOf( arguments.input, "documentId" ), "documentId", variables.ERROR );
		var versionId    = reader.readId( reader.valueOf( arguments.input, "documentVersionId" ), "documentVersionId", variables.ERROR );
		var engagement   = engagementOf( arguments.firmId, arguments.user, acceptanceId );
		var document     = variables.documentService.get( arguments.firmId, arguments.user, documentId );

		if ( engagement.isEmpty() ) {
			throw( type = variables.ERROR, message = "Choose an acceptance of this firm.", extendedInfo = "acceptanceId" );
		}

		if ( document.isEmpty() || !engagement.matters.some( ( m ) => m.id == document.matterId ) ) {
			throw( type = variables.ERROR, message = "Choose a document of a matter this engagement covers.", extendedInfo = "documentId" );
		}

		var chosen = document.versions.filter( ( v ) => versionId == 0 || v.id == versionId );

		if ( chosen.isEmpty() ) {
			throw( type = variables.ERROR, message = "That is not a version of this document.", extendedInfo = "documentVersionId" );
		}

		var made = {};

		transaction {
			made = variables.links.insert(
				arguments.firmId,
				{
					"acceptanceId"      : acceptanceId,
					"documentVersionId" : chosen[ 1 ].id,
					"attachedByUserId"  : val( arguments.user.id ),
					"attachedByName"    : left( arguments.user.name, 150 )
				}
			);
			note( arguments.firmId, arguments.user, document.matterId, "Attached to an engagement: #document.title#, version #chosen[ 1 ].versionNumber#" );
		}

		return get( arguments.firmId, arguments.user, made.id );
	}

	/** @throws Matters.HoldInUse while one of the engagement's matters is on a legal hold */
	function detach( required numeric firmId, required struct user, required numeric id ){
		var link = get( arguments.firmId, arguments.user, arguments.id );

		if ( link.isEmpty() ) {
			return this;
		}

		var matterIds = engagementOf( arguments.firmId, arguments.user, link.acceptanceId ).matters.map( ( m ) => m.id );

		transaction {
			variables.holds.requireNotHeld( arguments.firmId, matterIds );
			variables.links.deleteInFirm( arguments.firmId, link.id );
			note( arguments.firmId, arguments.user, link.matterId, "Taken off an engagement: #link.title#, version #link.versionNumber#" );
		}

		return this;
	}

	/* ----------------------------------------------------------- internals */

	private struct function engagementOf( required numeric firmId, required struct user, required numeric acceptanceId ){
		var acceptance = arguments.acceptanceId > 0 ? variables.acceptances.findInFirm( arguments.firmId, arguments.acceptanceId ) : {};

		return acceptance.isEmpty() ? {} : variables.engagements.get( arguments.firmId, arguments.user, acceptance.engagementId );
	}

	private function note( required numeric firmId, required struct user, required numeric matterId, required string summary ){
		variables.timeline.add( arguments.firmId, arguments.matterId, "document", arguments.summary, "", val( arguments.user.id ), arguments.user.name );
	}

}
