/**
 * Counting working days for the trust deadlines (Uniform General Rules).
 *
 * A working day is Monday to Friday and not one of the holidays the firm has
 * recorded. Public holidays are declared year by year, so we do not guess
 * them: a holiday the firm has not recorded is counted as a working day,
 * which makes a deadline, and the first day to withdraw costs, fall early.
 *
 * The day something happened is day nothing: the count starts the day after.
 *
 *   entries         5 working days after the transaction's date (rr 44, 45 and 47)
 *   reconciliation  15 working days after the month ends (r 48(3))
 *   costs on a bill the day after 7 business days have passed since the
 *                   person was given the bill (r 42(3)(b))
 */
component singleton {

	property name="holidays" inject="TrustHolidayRepository@trust";
	property name="clock"    inject="Clock@billing";
	property name="reader"   inject="ValueReader@clients";

	variables.ERROR               = "Trust.InvalidInput";
	variables.ENTRY_DAYS          = 5;
	variables.RECONCILIATION_DAYS = 15;
	variables.OBJECTION_DAYS      = 7;

	/** The firm's holidays as `{ "2026-12-25" : true }`. Read once, then count many dates with it. */
	struct function daysOff( required numeric firmId ){
		var found = {};

		for ( var holiday in variables.holidays.listForFirm( arguments.firmId ) ) {
			found[ holiday.holidayOn ] = true;
		}

		return found;
	}

	/** The nth working day after a day. */
	string function add( required string day, required numeric count, required struct daysOff ){
		var current = arguments.day;
		var counted = 0;

		while ( counted < arguments.count ) {
			current = variables.clock.addDays( current, 1 );

			if ( isWorkingDay( current, arguments.daysOff ) ) {
				counted++;
			}
		}

		return current;
	}

	/** The last day to record a transaction of this date. */
	string function recordBy( required string day, required struct daysOff ){
		return add( arguments.day, variables.ENTRY_DAYS, arguments.daysOff );
	}

	/** The last day to prepare the reconciliation for this month end. */
	string function reconcileBy( required string periodEnd, required struct daysOff ){
		return add( arguments.periodEnd, variables.RECONCILIATION_DAYS, arguments.daysOff );
	}

	/** The first day costs may be withdrawn on a bill given on this day and not objected to. */
	string function firstCostsDay( required string billGivenOn, required struct daysOff ){
		return variables.clock.addDays( add( arguments.billGivenOn, variables.OBJECTION_DAYS, arguments.daysOff ), 1 );
	}

	/* ----------------------------------------------------------- holidays */

	array function listHolidays( required numeric firmId ){
		return variables.holidays.listForFirm( arguments.firmId );
	}

	struct function getHoliday( required numeric firmId, required numeric id ){
		return arguments.id > 0 ? variables.holidays.findInFirm( arguments.firmId, arguments.id ) : {};
	}

	/** @input holidayOn, name */
	struct function addHoliday( required numeric firmId, required struct input ){
		return variables.holidays.insert( arguments.firmId, {
			"holidayOn" : reader.readDate( reader.valueOf( arguments.input, "holidayOn" ), "holidayOn", variables.ERROR, true ),
			"name"      : reader.readText( reader.valueOf( arguments.input, "name" ), "name", 150, variables.ERROR, true )
		} );
	}

	function removeHoliday( required numeric firmId, required numeric id ){
		variables.holidays.deleteInFirm( arguments.firmId, arguments.id );
	}

	/** Whether any holiday is recorded in this year: with none, the counts are probably early. */
	boolean function hasYear( required string year, required struct daysOff ){
		for ( var day in arguments.daysOff ) {
			if ( left( day, 4 ) == arguments.year ) {
				return true;
			}
		}

		return false;
	}

	private boolean function isWorkingDay( required string day, required struct daysOff ){
		var weekday = dayOfWeek( parseDateTime( arguments.day ) );

		return weekday > 1 && weekday < 7 && !structKeyExists( arguments.daysOff, arguments.day );
	}

}
