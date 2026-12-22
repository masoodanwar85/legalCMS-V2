/**
 * Who changed what, newest first. Read only: nothing can edit the log.
 *
 *     GET /api/v1/change-log       audit.view   ?userId= &resourceType= &resourceId= &action= &from= &to= &page=
 *         [ { id, madeAt, userId, userName, tokenName, action, resourceType, resourceId, title, changedFields } ]
 *     GET /api/v1/change-log/:id   audit.view   one entry, with `before` and `after`
 *
 * `from` and `to` are days in the firm's time zone. An entry about a matter
 * an ethical wall hides from the reader is left out, and answers 404.
 */
component extends="core.models.api.ApiHandler" {

	property name="reader" inject="ChangeLogReader@core";

	variables.permissions = { "index" : "audit.view", "show" : "audit.view" };

	function index( event, rc, prc ){
		try {
			var criteria = reader.criteriaFor( prc.currentFirm, prc.currentUser.getId(), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		var page = readPage( rc, reader.count( criteria ) );

		return respondPaged( event, reader.list( criteria, page.perPage, page.offset ), page );
	}

	function show( event, rc, prc ){
		var id    = structKeyExists( rc, "id" ) && isSimpleValue( rc.id ) && reFind( "^[0-9]{1,18}$", rc.id ) ? val( rc.id ) : 0;
		var entry = id ? reader.find( prc.currentFirm, prc.currentUser.getId(), id ) : {};

		if ( entry.isEmpty() ) {
			return fail( event, 404, "not_found", "No such entry." );
		}

		return respond( event = event, data = entry );
	}

}
