/**
 * The firm's staff: the people work is recorded against, with or without a login.
 *
 *     GET   /api/v1/staff        staff.view     paged
 *     GET   /api/v1/staff/:id    staff.view     with practising certificates
 *     POST  /api/v1/staff        staff.create
 *     PATCH /api/v1/staff/:id    staff.update   { ..., version? }
 *
 * Body fields: firstName, lastName, preferredName, initials, email, phone,
 * isFeeEarner, status, startedOn, endedOn (yyyy-mm-dd), jobTitleId, userId,
 * officeIds, primaryOfficeId, departmentIds. `officeIds` and `departmentIds`
 * replace the lists when sent.
 *
 * There is no delete: a person who leaves is made inactive with an end date,
 * because their matters and time still point at them.
 */
component extends="core.models.api.ApiHandler" {

	property name="staffService" inject="StaffService@core";

	variables.permissions = {
		"index"  : "staff.view",
		"show"   : "staff.view",
		"create" : "staff.create",
		"update" : "staff.update"
	};

	function index( event, rc, prc ){
		var firmId = prc.currentFirm.getId();
		var page   = readPage( rc, staffService.count( firmId ) );

		return respondPaged( event, staffService.list( firmId, page.perPage, page.offset ), page );
	}

	function show( event, rc, prc ){
		var person = findInFirm( rc, prc );

		if ( person.isEmpty() ) {
			return fail( event, 404, "not_found", "No such staff member." );
		}

		return respond( event = event, data = person );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "firstName", "lastName" ] ) ) {
			return;
		}

		try {
			var created = staffService.create( prc.currentFirm.getId(), rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "staff", created.id, {}, created );

		return respond( event = event, data = created, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var before = findInFirm( rc, prc );

		if ( before.isEmpty() ) {
			return fail( event, 404, "not_found", "No such staff member." );
		}

		if ( refuseIfStale( event, rc, before.version ) ) {
			return;
		}

		try {
			var after = staffService.update( prc.currentFirm.getId(), before.id, before.version, rc );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "staff", after.id, before, after );

		return respond( event = event, data = after );
	}

	private struct function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return {};
		}

		return staffService.get( prc.currentFirm.getId(), val( rc.id ) );
	}

}
