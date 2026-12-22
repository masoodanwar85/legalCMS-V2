/**
 * Time recording (plan module C02): time entries, timers, and write-ups or
 * write-downs of unbilled time.
 *
 * - An entry is priced when it is recorded: the minutes are rounded up to the
 *   matter's billing unit, and the rate in force that day (the matter's own,
 *   else the fee earner's) is kept on the entry with its amount. A later rate
 *   changes nothing already recorded.
 * - On a fixed-fee matter, time is recorded for the record and charged at
 *   nothing: the fee is billed as one line, so the work is not charged twice.
 * - An entry can be changed, adjusted or written off only while unbilled. On
 *   a draft invoice it is reserved; on an issued one it is billed for good.
 * - Adjustments are their own rows and never edited; the billable amount is
 *   the entry's amount plus its adjustments, and never below zero.
 */
component singleton {

	property name="entries"     inject="TimeEntryRepository@billing";
	property name="adjustments" inject="TimeAdjustmentRepository@billing";
	property name="timers"      inject="TimerRepository@billing";
	property name="costs"       inject="CostsService@billing";
	property name="staff"       inject="StaffRepository@core";
	property name="walls"       inject="MatterAccessService@matters";
	property name="reader"      inject="ValueReader@clients";
	property name="money"       inject="Money@billing";
	property name="clock"       inject="Clock@billing";
	property name="settings"    inject="coldbox:moduleSettings:billing";

	variables.ERROR  = "Billing.InvalidTime";
	variables.STATE  = "Billing.InvalidState";
	variables.STATES = [ "unbilled", "reserved", "billed", "written_off" ];

	/* ----------------------------------------------------------- reads */

	numeric function count( required numeric firmId, required struct user, required struct input ){
		return variables.entries.countSearch( arguments.firmId, val( arguments.user.id ), cleanFilters( arguments.firmId, arguments.user, arguments.input ) );
	}

	/** @input matterId, staffId, mine, state, from, to */
	array function list( required numeric firmId, required struct user, required struct input, numeric limit = 25, numeric offset = 0 ){
		return variables.entries.search(
			arguments.firmId,
			val( arguments.user.id ),
			cleanFilters( arguments.firmId, arguments.user, arguments.input ),
			arguments.limit,
			arguments.offset
		);
	}

	/** The entries `list` gives for the same input, added up for each person on each matter. */
	array function totalsByPersonAndMatter( required numeric firmId, required struct user, required struct input ){
		return variables.entries.totalsByPersonAndMatter(
			arguments.firmId,
			val( arguments.user.id ),
			cleanFilters( arguments.firmId, arguments.user, arguments.input )
		);
	}

	/** The entry with its adjustments, or {} when it is not there or not visible. */
	struct function get( required numeric firmId, required struct user, required numeric id ){
		var found = arguments.id > 0 ? variables.entries.findDetailed( arguments.firmId, arguments.id ) : {};

		if ( found.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, found.matterId ) ) {
			return {};
		}

		found[ "adjustments" ] = variables.adjustments.forEntry( arguments.firmId, found.id );

		return found;
	}

	/* ----------------------------------------------------------- entries */

	/**
	 * @input matterId, durationMinutes, description, and optionally workDate
	 *        (today), staffId (the user's own staff record), chargeable (true)
	 */
	struct function create( required numeric firmId, required struct user, required struct input ){
		var made = {};

		transaction {
			made = record( arguments.firmId, arguments.user, arguments.input, "" );
		}

		return get( arguments.firmId, arguments.user, made.id );
	}

	/**
	 * Only while unbilled. Changing the date, minutes, person or whether it
	 * is chargeable prices it again at the rates in force; that is refused
	 * once it has been adjusted, since the adjustment was made to the old
	 * amount.
	 */
	struct function update(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = requireUnbilled( arguments.firmId, arguments.user, arguments.id );
		var data    = {};

		if ( structKeyExists( arguments.input, "description" ) ) {
			data[ "description" ] = reader.readText( arguments.input.description, "description", 2000, variables.ERROR, true );
		}

		var repricing = false;

		for ( var field in [ "workDate", "durationMinutes", "staffId", "chargeable" ] ) {
			if ( structKeyExists( arguments.input, field ) ) {
				repricing = true;
			}
		}

		if ( repricing ) {
			if ( !current.adjustments.isEmpty() ) {
				throw( type = variables.STATE, message = "This entry has been written up or down, so its time and rate can no longer change. Write it off and record it again." );
			}

			var merged = {
				"workDate"        : reader.valueOf( arguments.input, "workDate", current.workDate ),
				"durationMinutes" : reader.valueOf( arguments.input, "durationMinutes", current.durationMinutes ),
				"staffId"         : reader.valueOf( arguments.input, "staffId", current.staffId ),
				"chargeable"      : reader.valueOf( arguments.input, "chargeable", current.chargeBasis != "no_charge" )
			};

			data.append( priced( arguments.firmId, current.matterId, merged ) );
		}

		variables.entries.updateInFirm( arguments.firmId, current.id, arguments.version, data );

		return get( arguments.firmId, arguments.user, current.id );
	}

	/** Not to be billed, with the reason. Only while unbilled. */
	struct function writeOff(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = requireUnbilled( arguments.firmId, arguments.user, arguments.id );

		variables.entries.updateInFirm( arguments.firmId, current.id, arguments.version, {
			"status"         : "written_off",
			"writeOffReason" : reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 500, variables.ERROR, true )
		} );

		return get( arguments.firmId, arguments.user, current.id );
	}

	/**
	 * Write an hourly entry up or down by an amount, with the reason.
	 *
	 * @input amountChange (negative to write down), reason
	 */
	struct function adjust(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = requireUnbilled( arguments.firmId, arguments.user, arguments.id );

		if ( current.chargeBasis != "hourly" ) {
			throw( type = variables.STATE, message = "Only time charged by the hour can be written up or down." );
		}

		var change = variables.money.read( reader.valueOf( arguments.input, "amountChange" ), "amountChange", variables.ERROR, false, true );
		var reason = reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 500, variables.ERROR, true );

		if ( variables.money.compareAmounts( variables.money.add( current.billableAmount, change ), 0 ) < 0 ) {
			throw( type = variables.ERROR, message = "That would take the entry below nothing. Write it off instead.", extendedInfo = "amountChange" );
		}

		transaction {
			// Moves the entry's version, so a second adjustment made from the
			// same screen is refused as stale rather than stacking.
			variables.entries.updateInFirm( arguments.firmId, current.id, arguments.version, {} );
			variables.adjustments.insert( arguments.firmId, {
				"timeEntryId"     : current.id,
				"amountChange"    : change,
				"reason"          : reason,
				"createdByUserId" : val( arguments.user.id ),
				"createdByName"   : arguments.user.name
			} );
		}

		return get( arguments.firmId, arguments.user, current.id );
	}

	/* ----------------------------------------------------------- timers */

	/** The user's running timer, or {}. */
	struct function runningTimer( required numeric firmId, required struct user ){
		var mine = variables.staff.findByUserId( arguments.firmId, val( arguments.user.id ) );

		if ( mine.isEmpty() ) {
			return {};
		}

		var timer = variables.timers.runningFor( arguments.firmId, mine.id );

		// A wall put up after it started: say only that it runs, so it can be stopped.
		if ( !timer.isEmpty() && !variables.walls.canSee( arguments.firmId, arguments.user, timer.matterId ) ) {
			return { "id" : timer.id, "startedAt" : timer.startedAt, "version" : timer.version, "matterHidden" : true };
		}

		return timer;
	}

	/** @input matterId, description? */
	struct function startTimer( required numeric firmId, required struct user, required struct input ){
		var mine     = ownStaff( arguments.firmId, arguments.user );
		var matterId = visibleMatter( arguments.firmId, arguments.user, arguments.input );
		var made     = {};

		try {
			transaction {
				variables.walls.requireOpen( arguments.firmId, matterId, variables.ERROR, "record time" );
				made = variables.timers.insert( arguments.firmId, {
					"staffId"     : mine.id,
					"matterId"    : matterId,
					"description" : reader.readText( reader.valueOf( arguments.input, "description" ), "description", 2000, variables.ERROR ),
					"startedAt"   : now()
				} );
			}

			return made;
		} catch ( any e ) {
			if ( ( e.type ?: "" ) == "Records.AlreadyExists" ) {
				throw( type = "Billing.TimerExists", message = "You already have a timer running. Stop it first." );
			}

			rethrow;
		}
	}

	/**
	 * Stop the user's timer and record the time, rounded up to the minute.
	 *
	 * @input description? (the timer's own when not given), chargeable?
	 * @return The time entry made.
	 */
	struct function stopTimer( required numeric firmId, required struct user, required numeric id, required struct input ){
		var mine  = ownStaff( arguments.firmId, arguments.user );
		var timer = variables.timers.findInFirm( arguments.firmId, arguments.id );

		if ( timer.isEmpty() || timer.staffId != mine.id ) {
			throw( type = "Billing.NotFound", message = "No such timer." );
		}

		if ( len( timer.stoppedAt ) ) {
			throw( type = variables.STATE, message = "This timer has already been stopped." );
		}

		var stoppedAt = now();

		// The matter closed, or a wall went up, while it ran: stop it so a new
		// one can start, but record nothing on a matter that cannot take it.
		if ( !canRecordOn( arguments.firmId, arguments.user, timer.matterId ) ) {
			variables.timers.stop( arguments.firmId, timer.id, stoppedAt, 0 );

			throw(
				type         = variables.ERROR,
				message      = "The timer is stopped, but its matter is closed or no longer open to you, so no time was recorded.",
				extendedInfo = "matterId"
			);
		}

		var seconds   = max( 1, variables.timers.secondsRun( arguments.firmId, timer.id, stoppedAt ) );
		var given     = reader.valueOf( arguments.input, "description" );
		var made      = {};

		transaction {
			made = record(
				arguments.firmId,
				arguments.user,
				{
					"matterId"        : timer.matterId,
					"staffId"         : mine.id,
					"durationMinutes" : min( 1440, ceiling( seconds / 60 ) ),
					"description"     : len( trim( given ) ) ? given : timer.description,
					"chargeable"      : reader.valueOf( arguments.input, "chargeable", true )
				},
				min( seconds, 86400 )
			);

			if ( !variables.timers.stop( arguments.firmId, timer.id, stoppedAt, made.id ) ) {
				throw( type = variables.STATE, message = "This timer has already been stopped." );
			}
		}

		return get( arguments.firmId, arguments.user, made.id );
	}

	/* ----------------------------------------------------------- internals */

	/** Call inside a `transaction`. */
	private struct function record( required numeric firmId, required struct user, required struct input, required any actualSeconds ){
		var matterId = visibleMatter( arguments.firmId, arguments.user, arguments.input );

		variables.walls.requireOpen( arguments.firmId, matterId, variables.ERROR, "record time" );

		var data     = priced( arguments.firmId, matterId, {
			"workDate"        : reader.valueOf( arguments.input, "workDate" ),
			"durationMinutes" : reader.valueOf( arguments.input, "durationMinutes" ),
			"staffId"         : reader.valueOf( arguments.input, "staffId", 0 ),
			"chargeable"      : reader.valueOf( arguments.input, "chargeable", true )
		}, arguments.user );

		data[ "matterId" ]        = matterId;
		data[ "description" ]     = reader.readText( reader.valueOf( arguments.input, "description" ), "description", 2000, variables.ERROR, true );
		data[ "actualSeconds" ]   = arguments.actualSeconds;
		data[ "status" ]          = "open";
		data[ "createdByUserId" ] = val( arguments.user.id );
		data[ "createdByName" ]   = arguments.user.name;

		return variables.entries.insert( arguments.firmId, data );
	}

	/**
	 * The priced fields of an entry: who, when, how long, and at what rate.
	 *
	 * @given workDate, durationMinutes, staffId (0: the user's own), chargeable
	 */
	private struct function priced( required numeric firmId, required numeric matterId, required struct given, struct user = {} ){
		var today    = variables.clock.today();
		var workDate = reader.readDate( arguments.given.workDate, "workDate", variables.ERROR );

		if ( !len( workDate ) ) {
			workDate = today;
		}

		if ( compare( workDate, today ) > 0 ) {
			throw( type = variables.ERROR, message = "Time cannot be recorded for a day that has not happened.", extendedInfo = "workDate" );
		}

		var minutes = readMinutes( arguments.given.durationMinutes );
		var staffId = reader.readId( arguments.given.staffId, "staffId", variables.ERROR );

		if ( staffId == 0 && !arguments.user.isEmpty() ) {
			staffId = ownStaff( arguments.firmId, arguments.user ).id;
		}

		if ( staffId == 0 || variables.staff.findInFirm( arguments.firmId, staffId ).isEmpty() ) {
			throw( type = variables.ERROR, message = "Choose a staff member of this firm.", extendedInfo = "staffId" );
		}

		var chargeable = arguments.given.chargeable;
		var rule       = variables.costs.ruleOn( arguments.firmId, arguments.matterId, workDate );
		var unit       = rule.isEmpty() ? variables.settings.billingUnitMinutes : rule.billingUnitMinutes;
		var data       = {
			"workDate"           : workDate,
			"staffId"            : staffId,
			"durationMinutes"    : minutes,
			"billingUnitMinutes" : unit,
			"chargeableMinutes"  : ceiling( minutes / unit ) * unit,
			"chargingRuleId"     : rule.isEmpty() ? 0 : rule.id,
			"staffBillingRateId" : 0,
			"hourlyRate"         : "0.00",
			"amount"             : "0.00"
		};

		if ( !isBoolean( chargeable ) ) {
			throw( type = variables.ERROR, message = "Must be true or false.", extendedInfo = "chargeable" );
		}

		if ( !chargeable ) {
			data[ "chargeBasis" ] = "no_charge";
			return data;
		}

		if ( !rule.isEmpty() && rule.basis == "fixed_fee" ) {
			data[ "chargeBasis" ] = "fixed_fee";
			return data;
		}

		var rate = rule.isEmpty() ? "" : rule.hourlyRate;

		if ( !len( rate ) ) {
			var staffRate = variables.costs.rateOn( arguments.firmId, staffId, workDate );

			if ( staffRate.isEmpty() ) {
				throw(
					type         = variables.ERROR,
					message      = "No billing rate is set for this person on #workDate#. Set one, or record the time as not chargeable.",
					extendedInfo = "staffId"
				);
			}

			rate = staffRate.hourlyRate;
			data[ "staffBillingRateId" ] = staffRate.id;
		}

		data[ "chargeBasis" ] = "hourly";
		data[ "hourlyRate" ]  = rate;
		data[ "amount" ]      = variables.money.forMinutes( rate, data.chargeableMinutes );

		return data;
	}

	private numeric function readMinutes( required any given ){
		var typed = isSimpleValue( arguments.given ) ? trim( toString( arguments.given ) ) : "";

		if ( !reFind( "^[0-9]{1,4}$", typed ) || val( typed ) < 1 || val( typed ) > 1440 ) {
			throw( type = variables.ERROR, message = "Enter the minutes worked, from 1 to 1440.", extendedInfo = "durationMinutes" );
		}

		return val( typed );
	}

	private struct function requireUnbilled( required numeric firmId, required struct user, required numeric id ){
		var current = get( arguments.firmId, arguments.user, arguments.id );

		if ( current.isEmpty() ) {
			throw( type = "Billing.NotFound", message = "No such time entry." );
		}

		if ( current.billingState != "unbilled" ) {
			throw( type = variables.STATE, message = "Only unbilled time can be changed. This entry is #replace( current.billingState, '_', ' ' )#." );
		}

		return current;
	}

	/** The user's own staff record. */
	private struct function ownStaff( required numeric firmId, required struct user ){
		var mine = variables.staff.findByUserId( arguments.firmId, val( arguments.user.id ) );

		if ( mine.isEmpty() ) {
			throw( type = variables.ERROR, message = "Your login is not linked to a staff record, so time cannot be recorded as yours.", extendedInfo = "staffId" );
		}

		return mine;
	}

	/** Whether the user can see the matter and it is not closed. */
	private boolean function canRecordOn( required numeric firmId, required struct user, required numeric matterId ){
		if ( !variables.walls.canSee( arguments.firmId, arguments.user, arguments.matterId ) ) {
			return false;
		}

		return variables.walls.requireVisible( arguments.firmId, arguments.user, arguments.matterId ).status != "closed";
	}

	/** The matter id given, if the user can see it. */
	private numeric function visibleMatter( required numeric firmId, required struct user, required struct input ){
		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );

		if ( matterId == 0 ) {
			throw( type = variables.ERROR, message = "This field is required.", extendedInfo = "matterId" );
		}

		variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );

		return matterId;
	}

	private struct function cleanFilters( required numeric firmId, required struct user, required struct input ){
		var filters  = {};
		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );
		var staffId  = reader.readId( reader.valueOf( arguments.input, "staffId" ), "staffId", variables.ERROR );
		var mine     = reader.valueOf( arguments.input, "mine" );
		var state    = reader.valueOf( arguments.input, "state" );
		var from     = reader.readDate( reader.valueOf( arguments.input, "from" ), "from", variables.ERROR );
		var to       = reader.readDate( reader.valueOf( arguments.input, "to" ), "to", variables.ERROR );

		if ( matterId > 0 ) {
			filters[ "matterId" ] = matterId;
		}

		if ( staffId > 0 ) {
			filters[ "staffId" ] = staffId;
		}

		if ( isBoolean( mine ) && mine ) {
			var own = variables.staff.findByUserId( arguments.firmId, val( arguments.user.id ) );

			// Nobody's time, rather than everyone's, for a login with no staff record.
			filters[ "staffId" ] = own.isEmpty() ? -1 : own.id;
		}

		if ( len( state ) ) {
			filters[ "state" ] = reader.readChoice( state, variables.STATES, "state", variables.ERROR );
		}

		if ( len( from ) ) {
			filters[ "from" ] = from;
		}

		if ( len( to ) ) {
			filters[ "to" ] = to;
		}

		return filters;
	}

}
