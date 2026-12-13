/**
 * The firm's users, for the user admin screens (Group 4) and integrations.
 *
 *     GET   /api/v1/users        users.view
 *     GET   /api/v1/users/:id    users.view
 *     POST  /api/v1/users        users.create
 *     PATCH /api/v1/users/:id    users.update
 *
 * Every lookup is scoped to the request's firm. Another firm's user answers
 * 404, exactly like one that does not exist, so ids cannot be probed.
 */
component extends="core.models.api.ApiHandler" {

	property name="users" inject="UserService@core";

	variables.permissions = {
		"index"  : "users.view",
		"show"   : "users.view",
		"create" : "users.create",
		"update" : "users.update"
	};

	function index( event, rc, prc ){
		var firmId = prc.currentFirm.getId();
		var page   = readPage( rc, users.countUsersForFirm( firmId ) );
		var items  = users
			.getUsersForFirm( firmId, page.perPage, page.offset )
			.map( ( u ) => u.getMemento() );

		return respondPaged( event, items, page );
	}

	function show( event, rc, prc ){
		var user = findInFirm( rc, prc );

		if ( isNull( user ) ) {
			return fail( event, 404, "not_found", "No such user." );
		}

		return respond( event = event, data = user.getMemento() );
	}

	function create( event, rc, prc ){
		for ( var field in [ "name", "email", "password" ] ) {
			if ( !structKeyExists( rc, field ) ) {
				return fail( event, 422, "invalid", "[#field#] is required." );
			}
		}

		try {
			var user = users.createUser(
				firmId   = prc.currentFirm.getId(),
				name     = rc.name,
				email    = rc.email,
				password = rc.password
			);
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "create", "user", user.getId(), {}, user.getMemento() );

		return respond( event = event, data = user.getMemento(), statusCode = 201 );
	}

	function update( event, rc, prc ){
		var user = findInFirm( rc, prc );

		if ( isNull( user ) ) {
			return fail( event, 404, "not_found", "No such user." );
		}

		var before  = user.getMemento();
		var changes = { userId : user.getId() };

		// Only what was sent. `structKeyExists`, not elvis: an empty string is
		// a value the caller meant, and elvis would discard it.
		for ( var field in [ "name", "email", "status" ] ) {
			if ( structKeyExists( rc, field ) ) {
				changes[ field ] = rc[ field ];
			}
		}

		try {
			var updated = users.updateUser( argumentCollection = changes );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		recordChange( prc, "update", "user", updated.getId(), before, updated.getMemento() );

		return respond( event = event, data = updated.getMemento() );
	}

	/**
	 * The user named by `:id`, or null when there is none in this firm.
	 * A super admin belongs to no firm and is never listed or shown here.
	 */
	private function findInFirm( rc, prc ){
		if ( !structKeyExists( rc, "id" ) || !isNumeric( rc.id ) ) {
			return;
		}

		var user = users.getUserById( val( rc.id ) );

		if ( isNull( user ) || user.isSuperAdmin() || !user.belongsToFirm( prc.currentFirm.getId() ) ) {
			return;
		}

		return user;
	}

}
