/**
 * Money in and out of an estate. Read it with GET /api/v1/estates/:id. Never edited: reversed.
 *
 *     POST /api/v1/estate-journals               estates.manage   { estateId, kind, amount, journalDate, description?, reference?, and by kind:
 *                                                                   realisation        assetId, counterpartyName
 *                                                                   income, expense    counterpartyName, description
 *                                                                   liability_payment  liabilityId
 *                                                                   distribution       distributionLineId }
 *     POST /api/v1/estate-journals/:id/reverse   estates.approve  { reason, reversedOn, version }
 *
 * Both need the header Idempotency-Key: a repeat answers 200 with the first.
 */
component extends="estates.models.EstateJournalHandler" {

	property name="journalService" inject="EstateJournalService@estates";

	variables.permissions = {
		"create"  : "estates.manage",
		"reverse" : "estates.approve"
	};

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "estateId", "kind", "amount", "journalDate" ] ) ) {
			return;
		}

		return posted( event, () => journalService.create( prc.currentFirm.getId(), currentUser( prc ), rc, idempotencyKey( event ), auditor( prc ) ) );
	}

	function reverse( event, rc, prc ){
		var before = journalService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such estate entry." );
		}

		if ( refuseMissing( event, rc, [ "reason", "reversedOn", "version" ] ) ) {
			return;
		}

		// Once reversed, a repeat answers with the reversal, so the version is checked only until then.
		if ( before.status == "posted" && refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		return posted(
			event,
			() => journalService.reverse( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc, idempotencyKey( event ), auditor( prc ) )
		);
	}

}
