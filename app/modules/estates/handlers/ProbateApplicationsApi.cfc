/**
 * Applications for a grant. Read them with GET /api/v1/estates/:id.
 *
 *     POST  /api/v1/probate-applications              estates.manage  { estateId, grantKind, applicantNames, courtName, courtReference?,
 *                                                                       noticePublishedOn?, noticeReference?, note? }
 *     PATCH /api/v1/probate-applications/:id          estates.manage  until it is decided
 *     POST  /api/v1/probate-applications/:id/lodge    estates.manage  { lodgedOn, courtReference?, version }
 *     POST  /api/v1/probate-applications/:id/decide   estates.manage  { outcome (refused|withdrawn), decidedOn, outcomeNote, version }
 *
 * A grant is recorded with POST /api/v1/probate-grants.
 */
component extends="billing.models.BillingHandler" {

	property name="probateService" inject="ProbateService@estates";

	variables.permissions = {
		"create" : "estates.manage",
		"update" : "estates.manage",
		"lodge"  : "estates.manage",
		"decide" : "estates.manage"
	};

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "estateId", "grantKind", "applicantNames", "courtName" ] ) ) {
			return;
		}

		return created( event, prc, "probate_application", () => probateService.createApplication( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

	function update( event, rc, prc ){
		var before = probateService.getApplication( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "probate_application",
			missingMessage  = "No such application.",
			before          = before,
			work            = () => probateService.updateApplication( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

	function lodge( event, rc, prc ){
		var before = probateService.getApplication( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "lodgedOn" ] ) ) {
			return;
		}

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "probate_application",
			missingMessage  = "No such application.",
			before          = before,
			work            = () => probateService.lodge( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

	function decide( event, rc, prc ){
		var before = probateService.getApplication( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "outcome", "decidedOn", "outcomeNote" ] ) ) {
			return;
		}

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "probate_application",
			missingMessage  = "No such application.",
			before          = before,
			work            = () => probateService.decide( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

}
