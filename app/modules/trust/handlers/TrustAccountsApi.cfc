/**
 * The firm's general trust accounts (Uniform Law s 137, Uniform General Rules r 35).
 *
 *     GET  /api/v1/trust-accounts             trust.view
 *     GET  /api/v1/trust-accounts/:id         trust.view
 *     POST /api/v1/trust-accounts             trust.manage  { accountName, institutionName, bsb, accountNumber, openedOn, note? }
 *     PUT  /api/v1/trust-accounts/:id         trust.manage  { accountName?, institutionName?, note?, version }
 *     POST /api/v1/trust-accounts/:id/close   trust.manage  { closedOn?, version }  only when every ledger is at nothing
 */
component extends="trust.models.TrustHandler" {

	property name="accountService" inject="TrustAccountService@trust";

	variables.permissions = {
		"index"  : "trust.view",
		"show"   : "trust.view",
		"create" : "trust.manage",
		"update" : "trust.manage",
		"close"  : "trust.manage"
	};

	function index( event, rc, prc ){
		return respond( event = event, data = accountService.listAccounts( prc.currentFirm.getId() ) );
	}

	function show( event, rc, prc ){
		var found = findInFirm( rc, prc );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such trust account." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "accountName", "institutionName", "bsb", "accountNumber", "openedOn" ] ) ) {
			return;
		}

		return created( event, prc, "trust_account", () => accountService.createAccount( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "trust_account",
			missingMessage  = "No such trust account.",
			before          = before,
			work            = () => accountService.updateAccount( prc.currentFirm.getId(), before.id, before.version, rc ),
			versionRequired = true
		);
	}

	function close( event, rc, prc ){
		var before = findInFirm( rc, prc );

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "trust_account",
			missingMessage  = "No such trust account.",
			before          = before,
			work            = () => accountService.closeAccount( prc.currentFirm.getId(), before.id, before.version, rc ),
			versionRequired = true
		);
	}

	private struct function findInFirm( rc, prc ){
		return accountService.getAccount( prc.currentFirm.getId(), routeId( rc ) );
	}

}
