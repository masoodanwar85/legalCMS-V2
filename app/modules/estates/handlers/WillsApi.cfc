/**
 * Wills and codicils.
 *
 *     GET   /api/v1/wills[?q=&status=&matterId=&page=]   estates.view
 *     GET   /api/v1/wills/:id                            estates.view     with appointments, gifts, residue and issues
 *     POST  /api/v1/wills                                estates.manage   { matterId, clientId, kind?, testatorName?, background?,
 *                                                                           funeralWishes?, otherWishes?, appointments?, gifts?, residue? }
 *     PATCH /api/v1/wills/:id                            estates.manage   a draft; a list that is sent replaces the whole list
 *     POST  /api/v1/wills/:id/approve                    estates.approve  { note?, version }
 *     POST  /api/v1/wills/:id/redraft                    estates.manage   { version }
 *     POST  /api/v1/wills/:id/sign                       estates.manage   { signedOn, signedAtPlace?, witnessNames?, signingNote?, version }
 *     POST  /api/v1/wills/:id/retire                     estates.manage   { retiredOn, reason, version }
 *     POST  /api/v1/wills/:id/generate                   documents.manage and estates.view
 *                                                                         { templateId, documentId?, title?, category?, inputs?, note?, version }
 *                                                                         a .docx and a PDF from the answers: { document, run }
 *     POST  /api/v1/wills/:id/original                   estates.manage and documents.view
 *                                                                         { documentId, documentVersionId?, version }: the signed copy
 *
 *     appointments  [ { role, contactId or personName, note? } ]
 *     gifts         [ { kind, description, amount?, contactId or recipientName, conditionText?, ifFails? } ]
 *     residue       [ { contactId or recipientName, shareNumerator, shareDenominator, conditionText?, ifFails? } ]
 */
component extends="billing.models.BillingHandler" {

	property name="willService"     inject="WillService@estates";
	property name="documentService" inject="DocumentService@documents";

	variables.permissions = {
		"index"    : "estates.view",
		"show"     : "estates.view",
		"create"   : "estates.manage",
		"update"   : "estates.manage",
		"approve"  : "estates.approve",
		"redraft"  : "estates.manage",
		"sign"     : "estates.manage",
		"retire"   : "estates.manage",
		// generate() asks for estates.view as well, and original() for documents.view.
		"generate" : "documents.manage",
		"original" : "estates.manage"
	};

	function index( event, rc, prc ){
		var firmId = prc.currentFirm.getId();

		try {
			var page = readPage( rc, willService.count( firmId, currentUser( prc ), rc ) );

			return respondPaged( event, willService.list( firmId, currentUser( prc ), rc, page.perPage, page.offset ), page );
		} catch ( any e ) {
			return failFromException( event, e );
		}
	}

	function show( event, rc, prc ){
		var found = willService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		if ( found.isEmpty() ) {
			return fail( event, 404, "not_found", "No such will." );
		}

		return respond( event = event, data = found );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "matterId", "clientId" ] ) ) {
			return;
		}

		return created( event, prc, "will", () => willService.create( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

	function update( event, rc, prc ){
		var before = willService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "will",
			missingMessage  = "No such will.",
			before          = before,
			work            = () => willService.update( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

	function approve( event, rc, prc ){
		var before = willService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "will",
			missingMessage  = "No such will.",
			before          = before,
			work            = () => willService.approve( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

	function redraft( event, rc, prc ){
		var before = willService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "will",
			missingMessage  = "No such will.",
			before          = before,
			work            = () => willService.redraft( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version ),
			versionRequired = true
		);
	}

	function sign( event, rc, prc ){
		var before = willService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "signedOn" ] ) ) {
			return;
		}

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "will",
			missingMessage  = "No such will.",
			before          = before,
			work            = () => willService.sign( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

	function retire( event, rc, prc ){
		var before = willService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "retiredOn", "reason" ] ) ) {
			return;
		}

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "will",
			missingMessage  = "No such will.",
			before          = before,
			work            = () => willService.retire( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

	function original( event, rc, prc ){
		if ( !authorization.can( prc.currentUser, "documents.view", prc.currentFirm.getId() ) ) {
			return fail( event, 403, "forbidden", "You do not have permission to see documents." );
		}

		var before = willService.get( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "documentId" ] ) ) {
			return;
		}

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "will",
			missingMessage  = "No such will.",
			before          = before,
			work            = () => willService.linkSigned( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

	function generate( event, rc, prc ){
		var firmId = prc.currentFirm.getId();

		if ( !authorization.can( prc.currentUser, "estates.view", firmId ) ) {
			return fail( event, 403, "forbidden", "You do not have permission to see wills." );
		}

		var will = willService.get( firmId, currentUser( prc ), routeId( rc ) );

		if ( will.isEmpty() ) {
			return fail( event, 404, "not_found", "No such will." );
		}

		if ( refuseMissing( event, rc, [ "templateId", "version" ] ) || refuseIfStale( event, rc, will.version ) ) {
			return;
		}

		// The document as it was, when a version is added to an existing one.
		var before = structKeyExists( rc, "documentId" ) && isNumeric( rc.documentId ) && val( rc.documentId ) > 0
			? documentService.get( firmId, currentUser( prc ), val( rc.documentId ) )
			: {};

		try {
			var made = willService.generate( firmId, currentUser( prc ), will, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "generation_run", made.run.id, {}, made.run );
		recordChange( prc, before.isEmpty() ? "create" : "update", "document", made.document.id, before, made.document );

		return respond( event = event, data = made, statusCode = 201 );
	}

}
