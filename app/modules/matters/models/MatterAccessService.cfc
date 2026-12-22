/**
 * Who may see a matter: the walls rule, and changes to it.
 *
 * Every other matters service asks `requireVisible` before it reads or
 * changes anything about a matter, so a user behind a wall gets the same
 * "no such matter" as for one that does not exist: a wall must not tell
 * them what it hides.
 *
 *   deny       the user is shut out of the matter, whatever their role
 *   allow      on a restricted matter, the user is let in; nobody else is
 *
 * Three refusals keep a firm from locking itself out by accident: you cannot
 * deny yourself, a restricted matter always keeps at least one `allow`, and
 * restricting a matter first allows the person doing it.
 */
component singleton {

	property name="matters"  inject="MatterRepository@matters";
	property name="access"   inject="MatterAccessRepository@matters";
	property name="timeline" inject="MatterEventRepository@matters";
	property name="reader"   inject="ValueReader@clients";

	variables.ERROR = "Matters.InvalidAccess";

	/**
	 * The matter's row, if this user may see it.
	 *
	 * @user `{ id, name }`
	 * @throws Matters.NotFound otherwise, as for a matter that does not exist
	 */
	struct function requireVisible( required numeric firmId, required struct user, required numeric matterId ){
		var record = variables.matters.findInFirm( arguments.firmId, arguments.matterId );

		if ( record.isEmpty() || !variables.matters.isVisible( arguments.firmId, val( arguments.user.id ), arguments.matterId ) ) {
			throw( type = "Matters.NotFound", message = "No such matter." );
		}

		return record;
	}

	/** How many matters a wall hides from this user; a firm export is refused to them. */
	numeric function countHiddenFrom( required numeric firmId, required numeric userId ){
		return variables.matters.countHiddenFrom( arguments.firmId, arguments.userId );
	}

	/** The matters a wall hides from this user, for the change log: `[ { id, words } ]`, the words being what gives one away. */
	array function listHiddenFrom( required numeric firmId, required numeric userId ){
		return variables.matters.listHiddenFrom( arguments.firmId, arguments.userId );
	}

	boolean function canSee( required numeric firmId, required struct user, required numeric matterId ){
		return variables.matters.isVisible( arguments.firmId, val( arguments.user.id ), arguments.matterId );
	}

	/**
	 * Refuse new work on a closed matter. Locks the matter until the
	 * transaction ends, so it cannot close between this and the insert and
	 * take on work its closing checks never saw. Call inside the
	 * `transaction` that saves the work, before anything is written.
	 *
	 * @errorType The caller's own error type
	 * @toDo      What reopening would allow: "add a task"
	 */
	function requireOpen( required numeric firmId, required numeric matterId, required string errorType, required string toDo ){
		if ( variables.matters.lockRow( arguments.firmId, arguments.matterId ) == "closed" ) {
			throw( type = arguments.errorType, message = "This matter is closed. Reopen it to #arguments.toDo#.", extendedInfo = "matterId" );
		}
	}

	array function listFor( required numeric firmId, required struct user, required numeric matterId ){
		requireVisible( arguments.firmId, arguments.user, arguments.matterId );

		return variables.access.listFor( arguments.firmId, arguments.matterId );
	}

	struct function getEntry( required numeric firmId, required struct user, required numeric id ){
		var entry = variables.access.findInFirm( arguments.firmId, arguments.id );

		if ( entry.isEmpty() || !canSee( arguments.firmId, arguments.user, entry.matterId ) ) {
			return {};
		}

		return entry;
	}

	/**
	 * @input matterId, userId, access (allow | deny), reason?
	 * @return the matter's access list
	 */
	array function put( required numeric firmId, required struct user, required struct input ){
		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );
		var record   = requireVisible( arguments.firmId, arguments.user, matterId );
		var userId   = reader.readId( reader.valueOf( arguments.input, "userId" ), "userId", variables.ERROR );
		var level    = reader.readChoice( reader.valueOf( arguments.input, "access" ), [ "allow", "deny" ], "access", variables.ERROR );
		var reason   = reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 500, variables.ERROR );
		var person   = userId > 0 ? variables.access.userInFirm( arguments.firmId, userId ) : {};

		if ( person.isEmpty() ) {
			throw( type = variables.ERROR, message = "Choose a user of this firm.", extendedInfo = "userId" );
		}

		if ( level == "deny" && userId == val( arguments.user.id ) ) {
			throw( type = variables.ERROR, message = "You cannot wall yourself out of a matter.", extendedInfo = "userId" );
		}

		transaction {
			variables.access.put( arguments.firmId, matterId, userId, level, reason, arguments.user.name );
			refuseIfNobodyLeft( arguments.firmId, record );
			variables.timeline.add(
				arguments.firmId,
				matterId,
				"access",
				"Ethical wall changed",
				"",
				val( arguments.user.id ),
				arguments.user.name
			);
		}

		return variables.access.listFor( arguments.firmId, matterId );
	}

	function remove( required numeric firmId, required struct user, required numeric id ){
		var entry = getEntry( arguments.firmId, arguments.user, arguments.id );

		if ( entry.isEmpty() ) {
			throw( type = "Matters.NotFound", message = "No such access entry." );
		}

		var record = requireVisible( arguments.firmId, arguments.user, entry.matterId );

		transaction {
			variables.access.deleteInFirm( arguments.firmId, arguments.id );
			refuseIfNobodyLeft( arguments.firmId, record );
			variables.timeline.add(
				arguments.firmId,
				entry.matterId,
				"access",
				"Ethical wall changed",
				"",
				val( arguments.user.id ),
				arguments.user.name
			);
		}

		return this;
	}

	/**
	 * Restrict a matter to named users, or lift the restriction. Restricting
	 * first allows the person doing it, so they are not shut out.
	 */
	struct function setRestricted(
		required numeric firmId,
		required struct user,
		required numeric matterId,
		required boolean restricted,
		required numeric version
	){
		var record = requireVisible( arguments.firmId, arguments.user, arguments.matterId );

		transaction {
			if ( arguments.restricted ) {
				variables.access.put(
					arguments.firmId,
					arguments.matterId,
					val( arguments.user.id ),
					"allow",
					"Restricted the matter",
					arguments.user.name
				);
			}

			variables.matters.updateInFirm( arguments.firmId, arguments.matterId, arguments.version, { "restricted" : arguments.restricted } );
			variables.timeline.add(
				arguments.firmId,
				arguments.matterId,
				"access",
				arguments.restricted ? "Matter restricted to named people" : "Restriction lifted",
				"",
				val( arguments.user.id ),
				arguments.user.name
			);
		}

		return variables.matters.findInFirm( arguments.firmId, arguments.matterId );
	}

	/** Inside a transaction: a throw here rolls back the change. */
	private function refuseIfNobodyLeft( required numeric firmId, required struct record ){
		var current = variables.matters.findInFirm( arguments.firmId, arguments.record.id );

		if ( current.restricted && variables.access.countAllowed( arguments.firmId, current.id ) == 0 ) {
			throw(
				type         = variables.ERROR,
				message      = "A restricted matter must let at least one person in.",
				extendedInfo = "access"
			);
		}
	}

}
