/**
 * What the court asked about an application.
 *
 *     POST  /api/v1/probate-requisitions              estates.manage  { applicationId, raisedOn, respondBy?, details }
 *     PATCH /api/v1/probate-requisitions/:id          estates.manage  until it is answered
 *     POST  /api/v1/probate-requisitions/:id/answer   estates.manage  { answeredOn, answer, version }
 *     POST  /api/v1/probate-requisitions/:id/deadline estates.manage and calendar.manage
 *                                                     { matterId, remindDaysBefore?, version }: a legal deadline for the respond-by day
 */
component extends="billing.models.BillingHandler" {

	property name="probateService" inject="ProbateService@estates";

	variables.permissions = {
		"create"   : "estates.manage",
		"update"   : "estates.manage",
		"answer"   : "estates.manage",
		// deadline() asks for calendar.manage as well.
		"deadline" : "estates.manage"
	};

	function deadline( event, rc, prc ){
		if ( !authorization.can( prc.currentUser, "calendar.manage", prc.currentFirm.getId() ) ) {
			return fail( event, 403, "forbidden", "You do not have permission to add deadlines." );
		}

		var before = probateService.getRequisition( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "matterId" ] ) ) {
			return;
		}

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "probate_requisition",
			missingMessage  = "No such requisition.",
			before          = before,
			work            = () => probateService.addDeadline( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "applicationId", "raisedOn", "details" ] ) ) {
			return;
		}

		return created( event, prc, "probate_requisition", () => probateService.createRequisition( prc.currentFirm.getId(), currentUser( prc ), rc ) );
	}

	function update( event, rc, prc ){
		var before = probateService.getRequisition( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "probate_requisition",
			missingMessage  = "No such requisition.",
			before          = before,
			work            = () => probateService.updateRequisition( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

	function answer( event, rc, prc ){
		var before = probateService.getRequisition( prc.currentFirm.getId(), currentUser( prc ), routeId( rc ) );

		if ( !before.isEmpty() && refuseMissing( event, rc, [ "answeredOn", "answer" ] ) ) {
			return;
		}

		return change(
			event           = event,
			rc              = rc,
			prc             = prc,
			resourceType    = "probate_requisition",
			missingMessage  = "No such requisition.",
			before          = before,
			work            = () => probateService.answerRequisition( prc.currentFirm.getId(), currentUser( prc ), before.id, before.version, rc ),
			versionRequired = true
		);
	}

}
