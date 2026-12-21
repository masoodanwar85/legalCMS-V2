/**
 * The firm's users, for the user admin screens (Group 4) and integrations.
 *
 *     GET   /api/v1/users        users.view
 *     GET   /api/v1/users/:id    users.view
 *     POST  /api/v1/users        users.create
 *     PATCH /api/v1/users/:id    users.update
 *     POST  /api/v1/users/:id/reset-two-step   users.update (an owner's: owners only)
 *
 * Resetting two-step turns it off for someone who has lost both their phone
 * and their recovery codes; they set it up again on their next sign-in if the
 * firm requires it. Recorded in the change log like any other edit.
 *
 * An update may send back the `version` it read; if the user has been saved
 * since, it answers 409 `stale` rather than overwriting that change.
 *
 * A user is returned with its roles. `roleIds` on a create or an update sets
 * the user's roles to exactly that list; `password` on an update resets it.
 *
 * Every lookup is scoped to the request's firm. Another firm's user answers
 * 404, exactly like one that does not exist, so ids cannot be probed.
 */
component extends="core.models.api.ApiHandler" {

	property name="users"     inject="UserService@core";
	property name="passwords" inject="PasswordService@core";
	property name="twoStep"   inject="TwoStepService@core";

	variables.permissions = {
		"index"  : "users.view",
		"show"   : "users.view",
		"create" : "users.create",
		"update" : "users.update",
		"resetTwoStep" : "users.update"
	};

	function index( event, rc, prc ){
		var firmId = prc.currentFirm.getId();
		var page   = readPage( rc, users.countUsersForFirm( firmId ) );
		var items  = [];

		// A loop, not `.map()`: a closure calling this component's private
		// method is one more ACF scoping question than needed.
		for ( var user in users.getUsersForFirm( firmId, page.perPage, page.offset ) ) {
			items.append( present( user ) );
		}

		return respondPaged( event, items, page );
	}

	function show( event, rc, prc ){
		var user = findInFirm( rc, prc );

		if ( isNull( user ) ) {
			return fail( event, 404, "not_found", "No such user." );
		}

		return respond( event = event, data = present( user ) );
	}

	function create( event, rc, prc ){
		if ( refuseMissing( event, rc, [ "name", "email", "password" ] ) ) {
			return;
		}

		if ( structKeyExists( rc, "roleIds" ) && !isArray( rc.roleIds ) ) {
			return fail( event, 422, "invalid", "[roleIds] must be an array of role ids.", { "roleIds" : "Must be a list of role ids." } );
		}

		try {
			// One transaction, so a bad role id cannot leave behind a user
			// with no roles.
			transaction {
				var user = users.createUser(
					firmId   = prc.currentFirm.getId(),
					name     = rc.name,
					email    = rc.email,
					password = rc.password
				);

				if ( structKeyExists( rc, "roleIds" ) ) {
					users.setRoles( user.getId(), rc.roleIds );
				}
			}
		} catch ( any e ) {
			return failFromException( event, e );
		}

		var after = present( user );

		recordChange( prc, "create", "user", user.getId(), {}, after );

		return respond( event = event, data = after, statusCode = 201 );
	}

	function update( event, rc, prc ){
		var user = findInFirm( rc, prc );

		if ( isNull( user ) ) {
			return fail( event, 404, "not_found", "No such user." );
		}

		if ( refuseIfStale( event, rc, user.getVersion() ) ) {
			return;
		}

		if ( structKeyExists( rc, "roleIds" ) && !isArray( rc.roleIds ) ) {
			return fail( event, 422, "invalid", "[roleIds] must be an array of role ids.", { "roleIds" : "Must be a list of role ids." } );
		}

		// Signing yourself out of the firm for good is never what was meant.
		if (
			user.getId() == prc.currentUser.getId()
			&& structKeyExists( rc, "status" )
			&& rc.status != "active"
		) {
			return fail( event, 422, "invalid", "You cannot deactivate your own account.", { "status" : "You cannot deactivate your own account." } );
		}

		var before  = present( user );
		var changes = { userId : user.getId() };

		// Only what was sent. `structKeyExists`, not elvis: an empty string is
		// a value the caller meant, and elvis would discard it.
		for ( var field in [ "name", "email", "status" ] ) {
			if ( structKeyExists( rc, field ) ) {
				changes[ field ] = rc[ field ];
			}
		}

		var newPassword = structKeyExists( rc, "password" ) && isSimpleValue( rc.password ) ? rc.password : "";

		try {
			// A weak password is refused before anything else is written, so a
			// 422 means nothing changed.
			if ( len( newPassword ) ) {
				passwords.validate( newPassword );
			}

			// One transaction, so a refusal part-way (the last owner, a bad
			// role id) leaves the user exactly as it was.
			transaction {
				var updated = users.updateUser( argumentCollection = changes );

				if ( structKeyExists( rc, "roleIds" ) ) {
					users.setRoles( user.getId(), rc.roleIds );
				}

				if ( len( newPassword ) ) {
					users.changePassword( user.getId(), newPassword );
				}
			}
		} catch ( any e ) {
			return failFromException( event, e );
		}

		var after = present( updated );

		// The memento holds no password, so neither does the change log.
		recordChange( prc, "update", "user", updated.getId(), before, after );

		return respond( event = event, data = after );
	}

	function resetTwoStep( event, rc, prc ){
		var user = findInFirm( rc, prc );

		if ( isNull( user ) ) {
			return fail( event, 404, "not_found", "No such user." );
		}

		var before = present( user );

		try {
			twoStep.reset( user, prc.currentUser );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		var after = present( user );

		recordChange( prc, "update", "user", user.getId(), before, after );

		return respond( event = event, data = after );
	}

	/**
	 * A user as the API shows it: the memento plus the roles it holds, so the
	 * admin screen needs one request per page rather than one per row.
	 */
	private struct function present( required core.models.auth.User user ){
		var memento = arguments.user.getMemento();

		memento[ "twoStepEnabled" ] = twoStep.isEnabled( arguments.user.getId() );

		memento[ "roles" ] = users
			.getRoles( arguments.user.getId() )
			.map( ( role ) => {
				return { "id" : role.getId(), "name" : role.getName(), "slug" : role.getSlug() };
			} );

		return memento;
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
