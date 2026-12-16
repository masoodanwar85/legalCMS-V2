/**
 * Who may see a proceeding, and who may be put on a deadline or a hearing.
 *
 * A proceeding has no wall of its own: it is visible to a user who can see
 * **every** one of its matters, and hidden (a 404) otherwise. Requiring all
 * of them fails closed: linking an open matter to a proceeding of a walled
 * matter cannot open the proceeding to people kept out of the walled one.
 * Its hearings, orders, filings and service follow it.
 */
component singleton {

	property name="walls"       inject="MatterAccessService@matters";
	property name="proceedings" inject="ProceedingRepository@calendar";
	property name="links"       inject="CourtLinkRepository@calendar";

	/**
	 * The proceeding, with `matters` (its linked matters), if the user can see
	 * all of them.
	 *
	 * @throws Proceedings.NotFound
	 */
	struct function requireProceeding( required numeric firmId, required struct user, required numeric id ){
		var found = arguments.id > 0 ? variables.proceedings.findInFirm( arguments.firmId, arguments.id ) : {};

		if ( found.isEmpty() || !canSeeProceeding( arguments.firmId, arguments.user, found.id ) ) {
			throw( type = "Proceedings.NotFound", message = "No such proceeding." );
		}

		found[ "matters" ] = variables.links.mattersOf( arguments.firmId, found.id );

		return found;
	}

	boolean function canSeeProceeding( required numeric firmId, required struct user, required numeric proceedingId ){
		var linked = variables.links.mattersOf( arguments.firmId, arguments.proceedingId );

		if ( linked.isEmpty() ) {
			return false;
		}

		for ( var link in linked ) {
			if ( !variables.walls.canSee( arguments.firmId, arguments.user, link.matterId ) ) {
				return false;
			}
		}

		return true;
	}

	/**
	 * Whether a staff member may be given work on this matter: active, and not
	 * walled out of it. Staff with no sign-in see nothing anyway.
	 */
	boolean function staffMayWorkOn( required numeric firmId, required numeric staffId, required numeric matterId ){
		var member = variables.links.staffMember( arguments.firmId, arguments.staffId );

		if ( member.isEmpty() || member.status != "active" ) {
			return false;
		}

		return member.userId == 0 || variables.walls.canSee( arguments.firmId, { "id" : member.userId }, arguments.matterId );
	}

	/** Active, and able to see every matter of the proceeding (so the proceeding itself). */
	boolean function staffMayWorkOnProceeding( required numeric firmId, required numeric staffId, required numeric proceedingId ){
		var linked = variables.links.mattersOf( arguments.firmId, arguments.proceedingId );

		if ( linked.isEmpty() ) {
			return false;
		}

		for ( var link in linked ) {
			if ( !staffMayWorkOn( arguments.firmId, arguments.staffId, link.matterId ) ) {
				return false;
			}
		}

		return true;
	}

}
