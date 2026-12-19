/**
 * Closing and reopening matters (plan B12).
 *
 *     start ──> open request, checks run ──(note each open point)──> close ──> closed
 *                     │                                                          │
 *                     └── cancel (with a reason)                  reopen (with a reason)
 *
 * - **Checks come from the modules that own the facts** (ClosureCheckRegistry):
 *   tasks, deadlines, proceedings, unbilled work, invoices, trust, sub-matters
 *   and original documents.
 * - **Nothing is refused for being open; it must be explained.** A matter may
 *   close with an unpaid invoice, or with money in trust for a good reason, so
 *   every point that is not clear needs a note instead.
 * - **Checked again at the moment of closing.** If anything has changed since
 *   the person looked, the matter stays open, the new findings are saved, and
 *   notes made about the old ones are gone.
 * - **History is kept for good.** Each closing and its reopening is a numbered
 *   cycle with the checks and notes it was closed on.
 *
 * Closing is not archiving or destroying. How long a file must be kept, legal
 * holds and disposal (plan D04) are not built and not implied.
 */
component singleton {

	property name="requests" inject="ClosureRequestRepository@matters";
	property name="checks"   inject="ClosureCheckRepository@matters";
	property name="cycles"   inject="ClosureCycleRepository@matters";
	property name="registry" inject="ClosureCheckRegistry@matters";
	property name="matters"  inject="MatterRepository@matters";
	property name="timeline" inject="MatterEventRepository@matters";
	property name="walls"    inject="MatterAccessService@matters";
	property name="clock"    inject="MatterClock@matters";
	property name="reader"   inject="ValueReader@clients";

	variables.ERROR = "Matters.InvalidClosure";

	/* ---------------------------------------------------------------- reads */

	/** `{ current: the open request or {}, cycles: every closing, newest first }` */
	struct function forMatter( required numeric firmId, required struct user, required numeric matterId ){
		variables.walls.requireVisible( arguments.firmId, arguments.user, arguments.matterId );

		var byId = {};
		var view = { "current" : {}, "cycles" : [] };

		for ( var record in variables.requests.listForFirm( arguments.firmId, 0, 0, { "matter_id" : arguments.matterId } ) ) {
			byId[ toString( record.id ) ] = withChecks( arguments.firmId, arguments.user, record );

			if ( record.status == "open" ) {
				view.current = byId[ toString( record.id ) ];
			}
		}

		for ( var cycle in variables.cycles.forMatter( arguments.firmId, arguments.matterId ) ) {
			// {} for a matter closed before closings were recorded.
			cycle[ "request" ] = structKeyExists( byId, toString( cycle.closureRequestId ) ) ? byId[ toString( cycle.closureRequestId ) ] : {};
			view.cycles.prepend( cycle );
		}

		return view;
	}

	/** One request with its checks, or {} when there is none or its matter is hidden. */
	struct function get( required numeric firmId, required struct user, required numeric id ){
		var record = arguments.id > 0 ? variables.requests.findInFirm( arguments.firmId, arguments.id ) : {};

		if ( record.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, record.matterId ) ) {
			return {};
		}

		return withChecks( arguments.firmId, arguments.user, record );
	}

	/* --------------------------------------------------------------- writes */

	/** Start closing a matter: run the checks and keep what they find. @input matterId, outcome */
	struct function start( required numeric firmId, required struct user, required struct input ){
		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );
		var outcome  = reader.readText( reader.valueOf( arguments.input, "outcome" ), "outcome", 20000, variables.ERROR, true );
		var matter   = variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );
		var made     = {};

		transaction {
			if ( variables.matters.lockRow( arguments.firmId, matter.id ) == "closed" ) {
				throw( type = variables.ERROR, message = "This matter is already closed.", extendedInfo = "matterId" );
			}

			if ( !variables.requests.listForFirm( arguments.firmId, 1, 0, { "matter_id" : matter.id, "status" : "open" } ).isEmpty() ) {
				throw( type = "Matters.ClosureAlreadyExists", message = "Closing this matter has already been started." );
			}

			made = variables.requests.insert(
				arguments.firmId,
				{
					"matterId"          : matter.id,
					"status"            : "open",
					"outcome"           : outcome,
					"requestedByUserId" : val( arguments.user.id ),
					"requestedByName"   : left( arguments.user.name, 150 )
				}
			);
			refresh( arguments.firmId, made );
			note( arguments.firmId, arguments.user, matter.id, "Closing started" );
		}

		return get( arguments.firmId, arguments.user, made.id );
	}

	/** Run the checks again. A finding that changed loses its note. */
	struct function recheck( required numeric firmId, required struct user, required numeric id ){
		var found = requireOpen( arguments.firmId, arguments.user, arguments.id );

		transaction {
			refresh( arguments.firmId, lockOpen( arguments.firmId, found ) );
		}

		return get( arguments.firmId, arguments.user, found.id );
	}

	/**
	 * Say why an open point is all right, or take the note back with "".
	 *
	 * @version The request as the person read it, so a note is never put on a
	 *          finding they have not seen.
	 * @input   checkKey, note
	 */
	struct function explain(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var found = requireOpen( arguments.firmId, arguments.user, arguments.id );
		var key   = reader.readText( reader.valueOf( arguments.input, "checkKey" ), "checkKey", 50, variables.ERROR, true );
		var text  = reader.readText( reader.valueOf( arguments.input, "note" ), "note", 1000, variables.ERROR );

		transaction {
			var current = lockOpen( arguments.firmId, found );

			requireVersion( current, arguments.version );

			var matching = variables.checks.forRequest( arguments.firmId, found.id ).filter( ( c ) => c.checkKey == key );

			if ( matching.isEmpty() || matching[ 1 ].result == "clear" ) {
				throw( type = variables.ERROR, message = "Choose a check that needs a note.", extendedInfo = "checkKey" );
			}

			variables.checks.updateInFirm(
				arguments.firmId,
				matching[ 1 ].id,
				matching[ 1 ].version,
				{
					"note"          : text,
					"notedByUserId" : len( text ) ? val( arguments.user.id ) : 0,
					"notedByName"   : len( text ) ? left( arguments.user.name, 150 ) : ""
				}
			);
			// Nobody may close on a note they have not read.
			variables.requests.updateInFirm( arguments.firmId, current.id, current.version, {} );
		}

		return get( arguments.firmId, arguments.user, found.id );
	}

	/** Stop closing. The request and what it found are kept. @input reason */
	struct function cancel(
		required numeric firmId,
		required struct user,
		required numeric id,
		required struct input
	){
		var found  = requireOpen( arguments.firmId, arguments.user, arguments.id );
		var reason = reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 1000, variables.ERROR, true );

		transaction {
			var current = lockOpen( arguments.firmId, found );

			decide( arguments.firmId, arguments.user, current, { "status" : "cancelled", "cancelledReason" : reason } );
			note( arguments.firmId, arguments.user, current.matterId, "Closing cancelled", reason );
		}

		return get( arguments.firmId, arguments.user, found.id );
	}

	/**
	 * Close the matter, if every check is clear or explained right now.
	 *
	 * @version The request as the person closing it read it.
	 */
	struct function close( required numeric firmId, required struct user, required numeric id, required numeric version ){
		var found   = requireOpen( arguments.firmId, arguments.user, arguments.id );
		var refusal = "";

		transaction {
			var current = lockOpen( arguments.firmId, found );

			requireVersion( current, arguments.version );

			if ( refresh( arguments.firmId, current ) ) {
				refusal = "Something changed since the checks were run. Look at them again before closing.";
			} else if ( !waitingOn( variables.checks.forRequest( arguments.firmId, current.id ) ).isEmpty() ) {
				refusal = "Say why each open point is all right before closing.";
			} else {
				var matter = variables.matters.findInFirm( arguments.firmId, current.matterId );
				var today  = variables.clock.today();

				variables.matters.updateInFirm( arguments.firmId, matter.id, matter.version, { "status" : "closed", "closedOn" : today } );
				decide( arguments.firmId, arguments.user, current, { "status" : "closed" } );
				variables.cycles.insert(
					arguments.firmId,
					{
						"matterId"         : matter.id,
						"cycleNumber"      : variables.cycles.forMatter( arguments.firmId, matter.id ).len() + 1,
						"closureRequestId" : current.id,
						"closedOn"         : today,
						"closedByUserId"   : val( arguments.user.id ),
						"closedByName"     : left( arguments.user.name, 150 )
					}
				);
				note( arguments.firmId, arguments.user, matter.id, "Matter closed", current.outcome, "status" );
			}
		}

		// Thrown here, not above: the new findings must be saved for the person to read.
		if ( len( refusal ) ) {
			throw( type = variables.ERROR, message = refusal, extendedInfo = "checks" );
		}

		return get( arguments.firmId, arguments.user, found.id );
	}

	/** Reopen a closed matter. @input reason */
	function reopen(
		required numeric firmId,
		required struct user,
		required numeric matterId,
		required numeric version,
		required struct input
	){
		var matter = variables.walls.requireVisible( arguments.firmId, arguments.user, arguments.matterId );
		var reason = reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 1000, variables.ERROR, true );

		transaction {
			if ( variables.matters.lockRow( arguments.firmId, matter.id ) != "closed" ) {
				throw( type = variables.ERROR, message = "This matter is not closed.", extendedInfo = "reason" );
			}

			variables.matters.updateInFirm( arguments.firmId, matter.id, arguments.version, { "status" : "open", "closedOn" : "" } );

			for ( var cycle in variables.cycles.forMatter( arguments.firmId, matter.id ) ) {
				if ( !len( cycle.reopenedOn ) ) {
					variables.cycles.updateInFirm(
						arguments.firmId,
						cycle.id,
						cycle.version,
						{
							"reopenedOn"       : variables.clock.today(),
							"reopenedByUserId" : val( arguments.user.id ),
							"reopenedByName"   : left( arguments.user.name, 150 ),
							"reopenedReason"   : reason
						}
					);
				}
			}

			note( arguments.firmId, arguments.user, matter.id, "Matter reopened", reason, "status" );
		}

		return this;
	}

	/* ----------------------------------------------------------- internals */

	private struct function requireOpen( required numeric firmId, required struct user, required numeric id ){
		var found = get( arguments.firmId, arguments.user, arguments.id );

		if ( found.isEmpty() ) {
			throw( type = "Matters.NotFound", message = "No such closing." );
		}

		return found;
	}

	/** The request as it stands once the matter is locked, if it is still open. Call inside a `transaction`. */
	private struct function lockOpen( required numeric firmId, required struct found ){
		variables.matters.lockRow( arguments.firmId, arguments.found.matterId );

		var current = variables.requests.findInFirm( arguments.firmId, arguments.found.id );

		if ( current.status != "open" ) {
			throw( type = variables.ERROR, message = "This closing is already #current.status#.", extendedInfo = "status" );
		}

		return current;
	}

	private function requireVersion( required struct current, required numeric version ){
		if ( arguments.current.version != arguments.version ) {
			throw( type = "Persistence.Stale", message = "The checks changed since you opened this. Reload it and look at them again." );
		}
	}

	/**
	 * Run the checks and store what they find. A finding that changed loses its
	 * note, and the request's version moves, so nobody can close or explain
	 * against findings they have not seen. Call inside a `transaction`.
	 *
	 * @return whether anything changed
	 */
	private boolean function refresh( required numeric firmId, required struct record ){
		var held    = {};
		var changed = false;
		var place   = 0;

		for ( var stored in variables.checks.forRequest( arguments.firmId, arguments.record.id ) ) {
			held[ stored.checkKey ] = stored;
		}

		for ( var finding in variables.registry.run( arguments.firmId, arguments.record.matterId ) ) {
			place++;

			var data = {
				"closureRequestId" : arguments.record.id,
				"checkKey"         : finding.key,
				"label"            : finding.label,
				"result"           : finding.result,
				"detail"           : finding.detail,
				"state"            : reader.valueOf( finding, "state" ),
				"countedMatterIds" : reader.valueOf( finding, "matterIds", [] ).toList(),
				"sortOrder"        : place
			};

			if ( !structKeyExists( held, finding.key ) ) {
				variables.checks.insert( arguments.firmId, data );
				changed = true;
				continue;
			}

			var was = held[ finding.key ];

			structDelete( held, finding.key );

			if ( was.result != data.result || compare( was.detail, data.detail ) != 0 || compare( was.state, data.state ) != 0 ) {
				data[ "note" ]          = "";
				data[ "notedByUserId" ] = 0;
				data[ "notedByName" ]   = "";
				variables.checks.updateInFirm( arguments.firmId, was.id, was.version, data );
				changed = true;
			}
		}

		// A check that no longer exists cannot be explained, so it must not hold the closing up.
		for ( var gone in held ) {
			variables.checks.deleteInFirm( arguments.firmId, held[ gone ].id );
			changed = true;
		}

		if ( changed ) {
			variables.requests.updateInFirm( arguments.firmId, arguments.record.id, arguments.record.version, {} );
		}

		return changed;
	}

	private function decide( required numeric firmId, required struct user, required struct current, required struct data ){
		var values = duplicate( arguments.data );

		values[ "decidedAt" ]       = now();
		values[ "decidedByUserId" ] = val( arguments.user.id );
		values[ "decidedByName" ]   = left( arguments.user.name, 150 );

		variables.requests.updateInFirm( arguments.firmId, arguments.current.id, arguments.current.version, values );
	}

	private array function waitingOn( required array found ){
		return arguments.found.filter( ( c ) => c.result != "clear" && !len( c.note ) );
	}

	/** The request and its checks as this user may see them. */
	private struct function withChecks( required numeric firmId, required struct user, required struct record ){
		var shown = duplicate( arguments.record );

		shown[ "checks" ] = variables.checks.forRequest( arguments.firmId, arguments.record.id );

		for ( var check in shown.checks ) {
			var counted = listToArray( check.countedMatterIds );

			// A matter counted then may have had a wall put up since.
			if ( variables.matters.visibleIds( arguments.firmId, val( arguments.user.id ), counted ).len() < counted.len() ) {
				check.append( { "result" : "clear", "detail" : variables.registry.nothingFound(), "note" : "", "notedByUserId" : "", "notedByName" : "" } );
			}

			// May hold a balance, which not everyone here may see.
			structDelete( check, "state" );
			structDelete( check, "countedMatterIds" );
		}

		shown[ "canClose" ] = arguments.record.status == "open" && waitingOn( shown.checks ).isEmpty();

		return shown;
	}

	private function note(
		required numeric firmId,
		required struct user,
		required numeric matterId,
		required string summary,
		string body = "",
		string kind = "closing"
	){
		variables.timeline.add( arguments.firmId, arguments.matterId, arguments.kind, arguments.summary, arguments.body, val( arguments.user.id ), arguments.user.name );
	}

}
