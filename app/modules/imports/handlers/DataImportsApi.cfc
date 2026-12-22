/**
 * Importing a firm's existing contacts, clients and open matters.
 *
 *     GET    /api/v1/data-imports              data.import   finished ones, and the caller's own unfinished one
 *     GET    /api/v1/data-imports/:id          data.import   with every row and what would become of it, while a preview
 *     POST   /api/v1/data-imports              data.import   multipart: file (.xlsx, from the template)
 *     POST   /api/v1/data-imports/:id/decide   data.import   { people?: { "14": { choice, match? } }, matters?: { ... } }
 *     POST   /api/v1/data-imports/:id/run      data.import   { confirmActing }; 202, saved in the background
 *     POST   /api/v1/data-imports/:id/undo     data.import   409 once any of its records has been changed or used
 *     DELETE /api/v1/data-imports/:id          data.import   a preview only
 *
 * Someone else's preview answers 404: it lists the firm's whole client base.
 */
component extends="documents.models.UploadApiHandler" {

	property name="importService" inject="ImportService@imports";

	variables.permissions = {
		"index"  : "data.import",
		"show"   : "data.import",
		"create" : "data.import",
		"remove" : "data.import",
		"decide" : "data.import",
		"run"    : "data.import",
		"undo"   : "data.import"
	};

	function index( event, rc, prc ){
		return respond( event = event, data = importService.list( prc.currentFirm.getId(), userOf( prc ) ) );
	}

	function show( event, rc, prc ){
		var found = importService.get( prc.currentFirm.getId(), userOf( prc ), idOf( rc ) );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such import." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		var staged = stageUpload();

		if ( structKeyExists( staged, "problem" ) ) {
			return fail( event, 422, "invalid", staged.problem, { "file" : staged.problem } );
		}

		try {
			var made = importService.upload( prc.currentFirm.getId(), userOf( prc ), staged, prc.currentToken.getId() );
		} catch ( any e ) {
			return failFromException( event, e );
		} finally {
			fileStore.removeStaging( staged.folder );
		}

		recordChange( prc, "create", "data_import", made.id, {}, logged( made ) );

		return respond( event = event, data = made, statusCode = 201 );
	}

	function decide( event, rc, prc ){
		// Logged by the service, which knows what was chosen before.
		try {
			var after = importService.decide( prc.currentFirm.getId(), userOf( prc ), idOf( rc ), rc, prc.currentToken.getId() );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		return respond( event = event, data = after );
	}

	function run( event, rc, prc ){
		var confirmed = structKeyExists( rc, "confirmActing" ) && isSimpleValue( rc.confirmActing ) && isBoolean( rc.confirmActing ) && rc.confirmActing;

		// The service logs this itself, with each record, inside its transaction.
		try {
			var started = importService.start( prc.currentFirm.getId(), userOf( prc ), idOf( rc ), confirmed, prc.currentToken.getId() );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		return respond( event = event, data = started, statusCode = 202 );
	}

	function undo( event, rc, prc ){
		try {
			var undone = importService.undo( prc.currentFirm.getId(), userOf( prc ), idOf( rc ), prc.currentToken.getId() );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		return respond( event = event, data = undone );
	}

	function remove( event, rc, prc ){
		var id = idOf( rc );

		try {
			importService.discard( prc.currentFirm.getId(), userOf( prc ), id );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "delete", "data_import", id, { "id" : id, "status" : "preview" }, {} );

		event.renderData( type = "json", data = "", statusCode = 204 );
	}

	/* ------------------------------------------------------------ internals */

	private struct function userOf( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

	private numeric function idOf( rc ){
		return structKeyExists( rc, "id" ) && isSimpleValue( rc.id ) && reFind( "^[0-9]{1,18}$", rc.id ) ? val( rc.id ) : 0;
	}

	/** Not the rows: the log would keep the client list that the import itself lets go of. */
	private struct function logged( required struct shown ){
		return { "id" : shown.id, "status" : shown.status, "originalName" : shown.originalName, "counts" : shown.counts };
	}

}
