/**
 * Trust ledgers: one for each person for each matter (Uniform General Rules r 47).
 *
 *     GET  /api/v1/trust-ledgers[?trustAccountId=&matterId=&status=&inDebit=&nonZero=&page=]   trust.view
 *     GET  /api/v1/trust-ledgers/:id[?from=&to=]   trust.view     entries with a running balance, authorities, statements
 *     POST /api/v1/trust-ledgers                   trust.receipt  { trustAccountId, matterId, personName, personAddress,
 *                                                                   clientId?, matterDescription? }
 *     POST /api/v1/trust-ledgers/:id/close         trust.manage   { closedOn?, version }  only at nothing
 */
component extends="trust.models.TrustHandler" {

	property name="accountService" inject="TrustAccountService@trust";

	variables.permissions = {
		"index"  : "trust.view",
		"show"   : "trust.view",
		"create" : "trust.receipt",
		"close"  : "trust.manage"
	};

	function index( event, rc, prc ){
		var firmId = prc.currentFirm.getId();

		try {
			var page = readPage( rc, accountService.countLedgers( firmId, currentUser( prc ), rc ) );

			return respondPaged( event, accountService.listLedgers( firmId, currentUser( prc ), rc, page.perPage, page.offset ), page );
		} catch ( any e ) {
			return failFromException( event, e );
		}
	}

	function show( event, rc, prc ){
		var found = {};

		try {
			found = accountService.getLedger( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such ledger." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "trustAccountId", "matterId", "personName", "personAddress" ] ) ) {
			return;
		}

		return created( event, prc, "trust_ledger", () => accountService.createLedger( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

	function close( event, rc, prc ){
		var before = accountService.visibleLedger( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "trust_ledger",
			missingMessage  = "No such ledger.",
			before          = before,
			work            = () => accountService.closeLedger( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

}
