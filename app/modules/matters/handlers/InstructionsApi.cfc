/**
 * What clients told the firm to do on a matter.
 *
 *     GET  /api/v1/instructions?matterId=   matters.view    newest first, replaced ones included
 *     POST /api/v1/instructions             matters.manage  { matterId, clientId, givenOn, givenHow, instruction,
 *                                                            givenByName?, authorityNote?, supersedesInstructionId? }
 *
 * No update or delete: a change is a new instruction that names the old one.
 */
component extends="core.models.api.ApiHandler" {

	property name="instructionService" inject="InstructionService@matters";

	variables.permissions = {
		"index"  : "matters.view",
		"create" : "matters.manage"
	};

	function index( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId" ] ) ) {
			return;
		}

		try {
			var found = instructionService.list( prc.currentFirm.getId(), currentUser( prc ), val( rc.matterId ) );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId", "clientId", "givenOn", "givenHow", "instruction" ] ) ) {
			return;
		}

		try {
			var created = instructionService.create( prc.currentFirm.getId(), currentUser( prc ), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "instruction", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

}
