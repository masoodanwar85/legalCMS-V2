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
 *
 *     appointments  [ { role, contactId or personName, note? } ]
 *     gifts         [ { kind, description, amount?, contactId or recipientName, conditionText?, ifFails? } ]
 *     residue       [ { contactId or recipientName, shareNumerator, shareDenominator, conditionText?, ifFails? } ]
 */
component extends="billing.models.BillingHandler" {

	property name="willService" inject="WillService@estates";

	variables.permissions = {
		"index"   : "estates.view",
		"show"    : "estates.view",
		"create"  : "estates.manage",
		"update"  : "estates.manage",
		"approve" : "estates.approve",
		"redraft" : "estates.manage",
		"sign"    : "estates.manage",
		"retire"  : "estates.manage"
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

}
