/**
 * Legal deadlines (plan module B07): court, statutory, limitation and
 * contractual dates on a matter.
 *
 * **Nothing here works out a legal deadline.** A person enters the date and
 * where it comes from; a second person verifies it against that source.
 *
 * - Every date it has had is kept: the original stays in `originalDueOn`, and
 *   each change is a revision with its reason. Changing the date clears the
 *   verification, so the new date is checked again.
 * - Whoever last set the date cannot verify it.
 * - A deadline is never deleted: it is met, or vacated with a reason.
 * - Adjourning a hearing does not touch any deadline (see ProceedingService).
 */
component singleton {

	property name="deadlines"   inject="DeadlineRepository@calendar";
	property name="revisions"   inject="DeadlineRevisionRepository@calendar";
	property name="proceedings" inject="ProceedingRepository@calendar";
	property name="links"       inject="CourtLinkRepository@calendar";
	property name="access"      inject="CourtAccess@calendar";
	property name="dates"       inject="LegalDates@calendar";
	property name="walls"       inject="MatterAccessService@matters";
	property name="timeline"    inject="MatterEventRepository@matters";
	property name="reader"      inject="ValueReader@clients";

	variables.ERROR   = "Deadlines.InvalidDeadline";
	variables.STATE   = "Deadlines.InvalidState";
	variables.KINDS   = [ "court", "statutory", "limitation", "contractual", "other" ];
	variables.SOURCES = [ "court_order", "court_rules", "legislation", "contract", "correspondence", "other" ];

	/* ----------------------------------------------------------- reads */

	numeric function count( required numeric firmId, required struct user, required struct input ){
		return variables.deadlines.countSearch( arguments.firmId, val( arguments.user.id ), cleanFilters( arguments.firmId, arguments.user, arguments.input ), variables.dates.today() );
	}

	/**
	 * @input matterId, proceedingId, status (open, the default; met; vacated;
	 *        all), due (overdue, week, month, reminders), unverified, mine,
	 *        unassigned (nobody responsible, on matters the user is responsible for, or for an owner with no responsible lawyer), from, to
	 */
	array function list( required numeric firmId, required struct user, required struct input, numeric limit = 25, numeric offset = 0 ){
		var today = variables.dates.today();
		var found = variables.deadlines.search(
			arguments.firmId,
			val( arguments.user.id ),
			cleanFilters( arguments.firmId, arguments.user, arguments.input ),
			today,
			arguments.limit,
			arguments.offset
		);

		return decorate( arguments.firmId, found, today );
	}

	/** The deadline with its revisions, or {} when it is not there or not visible. */
	struct function get( required numeric firmId, required struct user, required numeric id ){
		var found = arguments.id > 0 ? variables.deadlines.findInFirm( arguments.firmId, arguments.id ) : {};

		if ( found.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, found.matterId ) ) {
			return {};
		}

		var shown  = decorate( arguments.firmId, [ found ], variables.dates.today() )[ 1 ];
		var matter = variables.deadlines.matterOf( arguments.firmId, found.matterId );

		shown[ "matterNumber" ]    = matter.isEmpty() ? "" : matter.matterNumber;
		shown[ "matterTitle" ]     = matter.isEmpty() ? "" : matter.title;
		shown[ "revisions" ]       = variables.revisions.forDeadline( arguments.firmId, found.id );
		shown[ "proceedingTitle" ] = "";

		// Named only to someone who may see that proceeding.
		if (
			len( found.proceedingId )
			&& structKeyExists( arguments.user, "proceedingsView" ) && isBoolean( arguments.user.proceedingsView ) && arguments.user.proceedingsView
			&& variables.access.canSeeProceeding( arguments.firmId, arguments.user, found.proceedingId )
		) {
			var proceeding = variables.proceedings.findInFirm( arguments.firmId, found.proceedingId );

			shown[ "proceedingTitle" ] = proceeding.isEmpty() ? "" : proceeding.title;
		}

		return shown;
	}

	/* ---------------------------------------------------------- writes */

	/**
	 * @input matterId, title, kind, dueOn, sourceType, sourceReference, and
	 *        optionally dueTime, timezone, description, proceedingId,
	 *        remindDaysBefore, responsibleStaffId
	 */
	struct function create( required numeric firmId, required struct user, required struct input ){
		var made = {};

		transaction {
			made = add( arguments.firmId, arguments.user, arguments.input );
		}

		return get( arguments.firmId, arguments.user, made.id );
	}

	/**
	 * create() for a module that adds a deadline in its own transaction (a
	 * court's requisition). Call inside a `transaction`. @return the row
	 */
	struct function add( required numeric firmId, required struct user, required struct input ){
		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );

		if ( matterId == 0 ) {
			throw( type = variables.ERROR, message = "This field is required.", extendedInfo = "matterId" );
		}

		variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );

		var data = cleanDeadline( arguments.firmId, arguments.user, matterId, arguments.input, true );
		var due  = cleanDue( arguments.input, true );

		data.append( due );
		data[ "matterId" ]        = matterId;
		data[ "originalDueOn" ]   = due.dueOn;
		data[ "status" ]          = "open";
		data[ "dateSetByUserId" ] = val( arguments.user.id );

		variables.walls.requireOpen( arguments.firmId, matterId, variables.ERROR, "add a deadline" );

		var made = variables.deadlines.insert( arguments.firmId, data );

		variables.revisions.add(
			arguments.firmId,
			made.id,
			"",
			"",
			made.dueOn,
			made.dueTime,
			made.timezone,
			"Entered",
			made.sourceReference,
			arguments.user
		);
		note( arguments.firmId, arguments.user, matterId, "Deadline added: #made.title#", "Due #describeDue( made )#. Source: #made.sourceReference#" );

		return made;
	}

	/**
	 * Change what it is, but not its date (see reschedule). A new source
	 * clears the verification, since what was checked has changed.
	 */
	struct function update( required numeric firmId, required struct user, required numeric id, required numeric version, required struct input ){
		var found = requireDeadline( arguments.firmId, arguments.user, arguments.id );

		// The same date sent back (perhaps as "9:30") is fine; a different one is not.
		var sent = {
			dueOn    : structKeyExists( arguments.input, "dueOn" ) ? reader.readDate( arguments.input.dueOn, "dueOn", variables.ERROR ) : found.dueOn,
			dueTime  : structKeyExists( arguments.input, "dueTime" ) ? variables.dates.readTime( arguments.input.dueTime, "dueTime", variables.ERROR ) : found.dueTime,
			timezone : structKeyExists( arguments.input, "timezone" ) ? variables.dates.readZone( arguments.input.timezone, "timezone", variables.ERROR ) : found.timezone
		};

		for ( var key in [ "dueOn", "dueTime", "timezone" ] ) {
			if ( sent[ key ] != found[ key ] ) {
				throw( type = variables.ERROR, message = "Change the date with a reason instead (reschedule), so the old date is kept.", extendedInfo = key );
			}
		}

		requireOpen( found );

		var data    = cleanDeadline( arguments.firmId, arguments.user, found.matterId, arguments.input, false );
		var newType = structKeyExists( data, "sourceType" ) ? data.sourceType : found.sourceType;
		var newRef  = structKeyExists( data, "sourceReference" ) ? data.sourceReference : found.sourceReference;

		if ( newType == found.sourceType && newRef == found.sourceReference ) {
			variables.deadlines.updateInFirm( arguments.firmId, found.id, arguments.version, data );

			return get( arguments.firmId, arguments.user, found.id );
		}

		// A new source is a change to what was checked: it clears the
		// verification and is kept in the history like a new date.
		var reason = reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 1000, variables.ERROR );

		if ( !len( reason ) ) {
			reason = "Source changed";
		}

		data.append( unverified( arguments.user ) );

		transaction {
			variables.deadlines.updateInFirm( arguments.firmId, found.id, arguments.version, data );
			variables.revisions.add(
				arguments.firmId,
				found.id,
				found.dueOn,
				found.dueTime,
				found.dueOn,
				found.dueTime,
				found.timezone,
				reason,
				newRef,
				arguments.user,
				found.timezone,
				found.sourceReference
			);
			note(
				arguments.firmId,
				arguments.user,
				found.matterId,
				"Deadline source changed: #found.title#",
				"#found.sourceReference# to #newRef#. Reason: #reason#"
			);
		}

		return get( arguments.firmId, arguments.user, found.id );
	}

	/**
	 * A new date, with the reason. The old date is kept as a revision and the
	 * deadline must be verified again.
	 *
	 * @input dueOn, reason, and optionally dueTime, timezone, sourceReference
	 *        (the order or letter that moved it)
	 */
	struct function reschedule( required numeric firmId, required struct user, required numeric id, required numeric version, required struct input ){
		var found = requireOpen( requireDeadline( arguments.firmId, arguments.user, arguments.id ) );

		transaction {
			moveDate( arguments.firmId, arguments.user, found, arguments.version, arguments.input );
		}

		return get( arguments.firmId, arguments.user, found.id );
	}

	/** reschedule() for a module that owns the deadline's cause, inside its own transaction. @found an open deadline */
	function moveDate( required numeric firmId, required struct user, required struct found, required numeric version, required struct input ){
		var due    = cleanDue( arguments.input, true );
		var reason = reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 1000, variables.ERROR, true );
		var source = reader.readText( reader.valueOf( arguments.input, "sourceReference" ), "sourceReference", 255, variables.ERROR );

		// What is not sent stays as it was: a new day keeps its 4pm and its zone.
		if ( !structKeyExists( arguments.input, "dueTime" ) ) {
			due[ "dueTime" ] = arguments.found.dueTime;
		}

		if ( !structKeyExists( arguments.input, "timezone" ) || ( isSimpleValue( arguments.input.timezone ) && !len( trim( arguments.input.timezone ) ) ) ) {
			due[ "timezone" ] = arguments.found.timezone;
		}

		if ( due.dueOn == arguments.found.dueOn && due.dueTime == arguments.found.dueTime && due.timezone == arguments.found.timezone ) {
			throw( type = variables.ERROR, message = "That is the date it already has.", extendedInfo = "dueOn" );
		}

		var data = duplicate( due );

		data.append( unverified( arguments.user ) );

		if ( len( source ) ) {
			data[ "sourceReference" ] = source;
		}

		variables.deadlines.updateInFirm( arguments.firmId, arguments.found.id, arguments.version, data );
		variables.revisions.add(
			arguments.firmId,
			arguments.found.id,
			arguments.found.dueOn,
			arguments.found.dueTime,
			due.dueOn,
			due.dueTime,
			due.timezone,
			reason,
			source,
			arguments.user,
			arguments.found.timezone,
			len( source ) ? arguments.found.sourceReference : ""
		);
		note(
			arguments.firmId,
			arguments.user,
			arguments.found.matterId,
			"Deadline changed: #arguments.found.title#",
			"#describeDue( arguments.found )# to #describeDue( due )#. Reason: #reason#"
		);
	}

	/** Confirm the date against its source. Not by whoever last set the date. */
	struct function verify( required numeric firmId, required struct user, required numeric id, required numeric version ){
		var found = requireOpen( requireDeadline( arguments.firmId, arguments.user, arguments.id ) );

		if ( len( found.verifiedAt ) ) {
			throw( type = variables.STATE, message = "This deadline is already verified.", extendedInfo = "status" );
		}

		// Fail closed: when it is not known who set the date, nobody can be sure
		// they are a second person, so the date must be set again first.
		if ( !len( found.dateSetByUserId ) ) {
			throw(
				type         = variables.STATE,
				message      = "It is not recorded who set this date. Change its source or date so it is set again, then verify it.",
				extendedInfo = "status"
			);
		}

		if ( found.dateSetByUserId == val( arguments.user.id ) ) {
			throw(
				type         = variables.STATE,
				message      = "Someone other than the person who set this date must verify it against its source.",
				extendedInfo = "status"
			);
		}

		transaction {
			variables.deadlines.updateInFirm(
				arguments.firmId,
				found.id,
				arguments.version,
				{
					verifiedByUserId : val( arguments.user.id ),
					verifiedBy       : left( arguments.user.name, 150 ),
					verifiedAt       : now()
				}
			);
			note( arguments.firmId, arguments.user, found.matterId, "Deadline verified: #found.title#", "Due #describeDue( found )#. Source: #found.sourceReference#" );
		}

		return get( arguments.firmId, arguments.user, found.id );
	}

	/** Met: the step was taken in time. */
	struct function complete( required numeric firmId, required struct user, required numeric id, required numeric version ){
		var found = requireOpen( requireDeadline( arguments.firmId, arguments.user, arguments.id ) );

		transaction {
			markMet( arguments.firmId, arguments.user, found, arguments.version );
		}

		return get( arguments.firmId, arguments.user, found.id );
	}

	/** complete() inside the caller's transaction. @found an open deadline */
	function markMet( required numeric firmId, required struct user, required struct found, required numeric version ){
		variables.deadlines.updateInFirm(
			arguments.firmId,
			arguments.found.id,
			arguments.version,
			{ status : "met", completedAt : now(), completedBy : left( arguments.user.name, 150 ) }
		);
		note( arguments.firmId, arguments.user, arguments.found.matterId, "Deadline met: #arguments.found.title#" );
	}

	/** No longer applies (for example the order was set aside). @input reason */
	struct function vacate( required numeric firmId, required struct user, required numeric id, required numeric version, required struct input ){
		var found = requireOpen( requireDeadline( arguments.firmId, arguments.user, arguments.id ) );

		transaction {
			markVacated( arguments.firmId, arguments.user, found, arguments.version, arguments.input );
		}

		return get( arguments.firmId, arguments.user, found.id );
	}

	/** vacate() inside the caller's transaction. @input reason. @found an open deadline */
	function markVacated( required numeric firmId, required struct user, required struct found, required numeric version, required struct input ){
		var reason = reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 1000, variables.ERROR, true );

		variables.deadlines.updateInFirm(
			arguments.firmId,
			arguments.found.id,
			arguments.version,
			{ status : "vacated", completedAt : now(), completedBy : left( arguments.user.name, 150 ), closedReason : reason }
		);
		note( arguments.firmId, arguments.user, arguments.found.matterId, "Deadline vacated: #arguments.found.title#", reason );
	}

	/** Open again, with the reason. @input reason */
	struct function reopen( required numeric firmId, required struct user, required numeric id, required numeric version, required struct input ){
		var found  = requireDeadline( arguments.firmId, arguments.user, arguments.id );
		var reason = reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 1000, variables.ERROR, true );

		if ( found.status == "open" ) {
			throw( type = variables.STATE, message = "This deadline is already open.", extendedInfo = "status" );
		}

		transaction {
			variables.walls.requireOpen( arguments.firmId, found.matterId, variables.ERROR, "reopen a deadline" );
			variables.deadlines.updateInFirm( arguments.firmId, found.id, arguments.version, { status : "open", completedAt : "", completedBy : "", closedReason : "" } );
			note( arguments.firmId, arguments.user, found.matterId, "Deadline reopened: #found.title#", reason );
		}

		return get( arguments.firmId, arguments.user, found.id );
	}

	/**
	 * A deadline made from a verified court order obligation (called by
	 * ProceedingService inside its transaction, only for a verified
	 * obligation). It carries the obligation's verification.
	 */
	struct function createFromObligation(
		required numeric firmId,
		required struct user,
		required numeric matterId,
		required numeric proceedingId,
		required struct obligation,
		required struct order
	){
		// Guards of its own, whoever calls it.
		variables.walls.requireVisible( arguments.firmId, arguments.user, arguments.matterId );
		variables.walls.requireOpen( arguments.firmId, arguments.matterId, variables.ERROR, "add a deadline" );

		if (
			!len( arguments.obligation.verifiedAt )
			|| !len( arguments.obligation.recordedByUserId )
			|| arguments.obligation.verifiedByUserId == arguments.obligation.recordedByUserId
		) {
			throw( type = variables.STATE, message = "A second person must verify this obligation first.", extendedInfo = "status" );
		}

		var data = {
			matterId        : arguments.matterId,
			proceedingId    : arguments.proceedingId,
			kind            : "court",
			title           : left( arguments.obligation.description, 255 ),
			dueOn           : arguments.obligation.dueOn,
			dueTime         : arguments.obligation.dueTime,
			timezone        : arguments.obligation.timezone,
			originalDueOn   : arguments.obligation.dueOn,
			sourceType      : "court_order",
			sourceReference : left( "Order of #arguments.order.madeOn#, #arguments.obligation.pageReference#", 255 ),
			status          : "open",
			dateSetByUserId : val( arguments.obligation.recordedByUserId )
		};

		// The obligation's own verification covers this date: it is the same
		// date, checked against the same page of the same order, by someone
		// other than the person who recorded it.
		data[ "verifiedByUserId" ] = arguments.obligation.verifiedByUserId;
		data[ "verifiedBy" ]       = arguments.obligation.verifiedBy;
		data[ "verifiedAt" ]       = now();

		var made = variables.deadlines.insert( arguments.firmId, data );

		variables.revisions.add(
			arguments.firmId,
			made.id,
			"",
			"",
			made.dueOn,
			made.dueTime,
			made.timezone,
			"From court order obligation",
			made.sourceReference,
			arguments.user
		);
		note( arguments.firmId, arguments.user, arguments.matterId, "Deadline added: #made.title#", "Due #describeDue( made )#. Source: #made.sourceReference#" );

		return made;
	}

	/* ------------------------------------------------------- internals */

	/** @throws Deadlines.NotFound */
	struct function requireDeadline( required numeric firmId, required struct user, required numeric id ){
		var found = arguments.id > 0 ? variables.deadlines.findInFirm( arguments.firmId, arguments.id ) : {};

		if ( found.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, found.matterId ) ) {
			throw( type = "Deadlines.NotFound", message = "No such deadline." );
		}

		return found;
	}

	private struct function requireOpen( required struct found ){
		if ( arguments.found.status != "open" ) {
			throw( type = variables.STATE, message = "This deadline is #arguments.found.status#. Reopen it first.", extendedInfo = "status" );
		}

		return arguments.found;
	}

	private struct function unverified( required struct user ){
		return {
			dateSetByUserId  : val( arguments.user.id ),
			verifiedByUserId : 0,
			verifiedBy       : "",
			verifiedAt       : ""
		};
	}

	/** "2027-03-14 16:00 Australia/Sydney", or without the time. */
	private string function describeDue( required struct due ){
		return trim( arguments.due.dueOn & " " & arguments.due.dueTime ) & " " & arguments.due.timezone;
	}

	private struct function cleanDue( required struct input, required boolean mandatory ){
		return {
			dueOn    : reader.readDate( reader.valueOf( arguments.input, "dueOn" ), "dueOn", variables.ERROR, arguments.mandatory ),
			dueTime  : variables.dates.readTime( reader.valueOf( arguments.input, "dueTime" ), "dueTime", variables.ERROR ),
			timezone : variables.dates.readZone( reader.valueOf( arguments.input, "timezone" ), "timezone", variables.ERROR )
		};
	}

	private struct function cleanDeadline( required numeric firmId, required struct user, required numeric matterId, required struct input, required boolean isCreate ){
		var given = arguments.input;
		var data  = {};

		if ( arguments.isCreate || structKeyExists( given, "title" ) ) {
			data[ "title" ] = reader.readText( reader.valueOf( given, "title" ), "title", 255, variables.ERROR, true );
		}

		if ( arguments.isCreate || structKeyExists( given, "kind" ) ) {
			data[ "kind" ] = reader.readChoice( reader.valueOf( given, "kind" ), variables.KINDS, "kind", variables.ERROR );
		}

		if ( arguments.isCreate || structKeyExists( given, "sourceType" ) ) {
			data[ "sourceType" ] = reader.readChoice( reader.valueOf( given, "sourceType" ), variables.SOURCES, "sourceType", variables.ERROR );
		}

		// Where the date comes from, in words a second person can check:
		// "Order 3 of Registrar Lee, 12 May 2026, page 2".
		if ( arguments.isCreate || structKeyExists( given, "sourceReference" ) ) {
			data[ "sourceReference" ] = reader.readText( reader.valueOf( given, "sourceReference" ), "sourceReference", 255, variables.ERROR, true );
		}

		if ( structKeyExists( given, "description" ) ) {
			data[ "description" ] = reader.readText( given.description, "description", 20000, variables.ERROR );
		}

		if ( structKeyExists( given, "remindDaysBefore" ) ) {
			data[ "remindDaysBefore" ] = isSimpleValue( given.remindDaysBefore ) && !len( trim( given.remindDaysBefore ) )
				? ""
				: variables.dates.readWhole( given.remindDaysBefore, "remindDaysBefore", variables.ERROR, 0, 365 );
		}

		if ( structKeyExists( given, "proceedingId" ) ) {
			var proceedingId = reader.readId( given.proceedingId, "proceedingId", variables.ERROR );
			var linked       = false;

			if ( proceedingId > 0 ) {
				for ( var link in variables.links.mattersOf( arguments.firmId, proceedingId ) ) {
					if ( link.matterId == arguments.matterId ) {
						linked = true;
					}
				}

				// One the user cannot see reads as not there.
				if ( !linked || !variables.access.canSeeProceeding( arguments.firmId, arguments.user, proceedingId ) ) {
					throw( type = variables.ERROR, message = "Choose a proceeding of this matter.", extendedInfo = "proceedingId" );
				}
			}

			data[ "proceedingId" ] = proceedingId;
		}

		if ( structKeyExists( given, "responsibleStaffId" ) ) {
			var staffId = reader.readId( given.responsibleStaffId, "responsibleStaffId", variables.ERROR );

			if ( staffId > 0 && !variables.access.staffMayWorkOn( arguments.firmId, staffId, arguments.matterId ) ) {
				throw( type = variables.ERROR, message = "Choose an active staff member who can see this matter.", extendedInfo = "responsibleStaffId" );
			}

			data[ "responsibleStaffId" ] = staffId;
		}

		return data;
	}

	private struct function cleanFilters( required numeric firmId, required struct user, required struct input ){
		var given = arguments.input;
		var clean = {};

		if ( structKeyExists( given, "matterId" ) && len( given.matterId ) ) {
			var matterId = reader.readId( given.matterId, "matterId", variables.ERROR );

			variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );
			clean[ "matterId" ] = matterId;
		}

		if ( structKeyExists( given, "proceedingId" ) && len( given.proceedingId ) ) {
			clean[ "proceedingId" ] = reader.readId( given.proceedingId, "proceedingId", variables.ERROR );
		}

		var status = structKeyExists( given, "status" ) && isSimpleValue( given.status ) && len( given.status ) ? given.status : "open";

		clean[ "status" ] = status == "all" ? "" : reader.readChoice( status, [ "open", "met", "vacated" ], "status", variables.ERROR );

		if ( structKeyExists( given, "due" ) && isSimpleValue( given.due ) && len( given.due ) ) {
			clean[ "due" ] = reader.readChoice( given.due, [ "overdue", "week", "month", "reminders" ], "due", variables.ERROR );
		}

		if ( structKeyExists( given, "unverified" ) && isBoolean( given.unverified ) && given.unverified ) {
			clean[ "unverified" ] = true;
		}

		if ( structKeyExists( given, "mine" ) && isBoolean( given.mine ) && given.mine ) {
			clean[ "responsibleUserId" ] = val( arguments.user.id );
		}

		if ( structKeyExists( given, "unassigned" ) && isBoolean( given.unassigned ) && given.unassigned ) {
			clean[ "unassignedForUserId" ] = val( arguments.user.id );
		}

		for ( var key in [ "from", "to" ] ) {
			if ( structKeyExists( given, key ) && isSimpleValue( given[ key ] ) && len( given[ key ] ) ) {
				clean[ key ] = reader.readDate( given[ key ], key, variables.ERROR );
			}
		}

		return clean;
	}

	/** dueState, verified, and the responsible person's name. */
	private array function decorate( required numeric firmId, required array found, required string today ){
		var staffIds = [];

		for ( var item in arguments.found ) {
			if ( len( item.responsibleStaffId ) && !staffIds.find( item.responsibleStaffId ) ) {
				staffIds.append( item.responsibleStaffId );
			}
		}

		var names = variables.links.staffNames( arguments.firmId, staffIds );

		for ( var shown in arguments.found ) {
			shown[ "verified" ]        = len( shown.verifiedAt ) > 0;
			shown[ "dueState" ]        = variables.dates.dueState( shown.dueOn, shown.status == "open", arguments.today, shown.remindDaysBefore );
			shown[ "responsibleName" ] = len( shown.responsibleStaffId ) && structKeyExists( names, toString( shown.responsibleStaffId ) )
				? names[ toString( shown.responsibleStaffId ) ]
				: "";
		}

		return arguments.found;
	}

	private function note(
		required numeric firmId,
		required struct user,
		required numeric matterId,
		required string summary,
		string body = ""
	){
		variables.timeline.add(
			arguments.firmId,
			arguments.matterId,
			"deadline",
			left( arguments.summary, 255 ),
			arguments.body,
			val( arguments.user.id ),
			arguments.user.name
		);
	}

}
