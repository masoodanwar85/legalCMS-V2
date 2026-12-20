/**
 * Legal holds (plan D04): while a matter is on hold, its records are kept.
 *
 * - **A hold is on one matter**, so nobody working on it can miss the hold
 *   because it also covers a matter hidden from them.
 * - A matter may have several holds for different reasons; it is held until
 *   the last is released. A released hold is kept with why it was released.
 * - **Placing is easy, releasing is not.** Anyone who manages matters may
 *   place one; releasing has its own permission.
 * - A module that removes court records, events or evidence asks
 *   `requireNotHeld()` first. Drafts and who is on a matter are not covered;
 *   the change log keeps what those were.
 *
 * When the law requires a hold, and what it must cover, is the firm's
 * judgement. Nothing here decides it.
 */
component singleton {

	property name="holds"    inject="LegalHoldRepository@matters";
	property name="matters"  inject="MatterRepository@matters";
	property name="timeline" inject="MatterEventRepository@matters";
	property name="walls"    inject="MatterAccessService@matters";
	property name="reader"   inject="ValueReader@clients";

	variables.ERROR = "Matters.InvalidHold";

	/** The hold, or {} when there is none or its matter is hidden. */
	struct function get( required numeric firmId, required struct user, required numeric id ){
		var found = arguments.id > 0 ? variables.holds.findInFirm( arguments.firmId, arguments.id ) : {};

		return found.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, found.matterId ) ? {} : found;
	}

	/** Every hold on a matter, newest first. */
	array function forMatter( required numeric firmId, required struct user, required numeric matterId ){
		variables.walls.requireVisible( arguments.firmId, arguments.user, arguments.matterId );

		var found = [];

		for ( var hold in variables.holds.forMatter( arguments.firmId, arguments.matterId ) ) {
			found.prepend( hold );
		}

		return found;
	}

	/** On an open or a closed matter. @input matterId, reason */
	struct function place( required numeric firmId, required struct user, required struct input ){
		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );
		var reason   = reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 1000, variables.ERROR, true );
		var made     = {};

		variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );

		transaction {
			// So a removal that has already looked for a hold finishes first.
			variables.matters.lockRow( arguments.firmId, matterId );
			made = variables.holds.insert(
				arguments.firmId,
				{
					"matterId"       : matterId,
					"reason"         : reason,
					"placedByUserId" : val( arguments.user.id ),
					"placedByName"   : left( arguments.user.name, 150 )
				}
			);
			note( arguments.firmId, arguments.user, matterId, "Legal hold placed", reason );
		}

		return made;
	}

	/** @input reason */
	struct function release(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var found  = get( arguments.firmId, arguments.user, arguments.id );
		var reason = reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 1000, variables.ERROR, true );
		var after  = {};

		if ( found.isEmpty() ) {
			throw( type = "Matters.NotFound", message = "No such legal hold." );
		}

		if ( len( found.releasedAt ) ) {
			throw( type = variables.ERROR, message = "This legal hold has already been released.", extendedInfo = "status" );
		}

		transaction {
			// The matter first, as requireNotHeld() does, so the two cannot deadlock.
			variables.matters.lockRow( arguments.firmId, found.matterId );
			after = variables.holds.updateInFirm(
				arguments.firmId,
				found.id,
				arguments.version,
				{
					"releasedAt"       : now(),
					"releasedByUserId" : val( arguments.user.id ),
					"releasedByName"   : left( arguments.user.name, 150 ),
					"releaseReason"    : reason
				}
			);
			note( arguments.firmId, arguments.user, found.matterId, "Legal hold released", reason );
		}

		return after;
	}

	/**
	 * Refuse to remove a record of any of these matters while one is on hold.
	 * Locks the matters, so no hold can be placed between this and the
	 * removal. Call first inside the `transaction` that removes it.
	 */
	function requireNotHeld( required numeric firmId, required array matterIds ){
		var ids = duplicate( arguments.matterIds );

		// In id order, so two removals cannot each wait on the other.
		ids.sort( "numeric" );

		for ( var matterId in ids ) {
			variables.matters.lockRow( arguments.firmId, matterId );
		}

		for ( var matterId in ids ) {
			if ( variables.holds.isHeld( arguments.firmId, matterId ) ) {
				throw( type = "Matters.HoldInUse", message = "This matter is under a legal hold, so its records cannot be removed." );
			}
		}
	}

	private function note( required numeric firmId, required struct user, required numeric matterId, required string summary, required string body ){
		variables.timeline.add( arguments.firmId, arguments.matterId, "hold", arguments.summary, arguments.body, val( arguments.user.id ), arguments.user.name );
	}

}
