/**
 * Reading the local dates, times and time zones that court and legal dates
 * are kept in. A legal date is a day (and maybe a time) in a named zone,
 * never an instant converted to UTC.
 */
component singleton {

	/** The Australian zones a court or registry sits in. */
	variables.ZONES = [
		"Australia/Sydney",
		"Australia/Melbourne",
		"Australia/Brisbane",
		"Australia/Adelaide",
		"Australia/Darwin",
		"Australia/Perth",
		"Australia/Hobart",
		"Australia/Lord_Howe",
		"Australia/Eucla",
		"Australia/Broken_Hill"
	];

	variables.DEFAULT_ZONE = "Australia/Sydney";

	array function zones(){
		return duplicate( variables.ZONES );
	}

	string function defaultZone(){
		return variables.DEFAULT_ZONE;
	}

	/** `HH:MM` on a 24-hour clock, or "" for none. */
	string function readTime( required any given, required string field, required string errorType ){
		if ( !isSimpleValue( arguments.given ) ) {
			throw( type = arguments.errorType, message = "Must be a time (HH:MM, 24-hour).", extendedInfo = arguments.field );
		}

		var cleaned = trim( arguments.given );

		if ( !len( cleaned ) ) {
			return "";
		}

		// Accept 9:30 as well as 09:30, and drop seconds a browser may add,
		// but nothing else after the minutes.
		if ( !reFind( "^[0-9]{1,2}:[0-9]{2}(:[0-9]{2})?$", cleaned ) ) {
			throw( type = arguments.errorType, message = "Must be a time (HH:MM, 24-hour).", extendedInfo = arguments.field );
		}

		if ( reFind( "^[0-9]:", cleaned ) ) {
			cleaned = "0" & cleaned;
		}

		cleaned = left( cleaned, 5 );

		if ( !reFind( "^([01][0-9]|2[0-3]):[0-5][0-9]$", cleaned ) ) {
			throw( type = arguments.errorType, message = "Must be a time (HH:MM, 24-hour).", extendedInfo = arguments.field );
		}

		return cleaned;
	}

	/** One of the Australian zones; "" reads as the default. */
	string function readZone( required any given, required string field, required string errorType ){
		if ( !isSimpleValue( arguments.given ) ) {
			throw( type = arguments.errorType, message = "Choose a time zone.", extendedInfo = arguments.field );
		}

		var cleaned = trim( arguments.given );

		if ( !len( cleaned ) ) {
			return variables.DEFAULT_ZONE;
		}

		for ( var zone in variables.ZONES ) {
			if ( compare( zone, cleaned ) == 0 ) {
				return zone;
			}
		}

		throw( type = arguments.errorType, message = "Choose one of the Australian time zones.", extendedInfo = arguments.field );
	}

	/** A whole number between low and high. */
	numeric function readWhole(
		required any given,
		required string field,
		required string errorType,
		required numeric low,
		required numeric high
	){
		if ( !isSimpleValue( arguments.given ) || !reFind( "^-?[0-9]+$", trim( arguments.given ) ) ) {
			throw( type = arguments.errorType, message = "Must be a whole number.", extendedInfo = arguments.field );
		}

		var number = val( trim( arguments.given ) );

		if ( number < arguments.low || number > arguments.high ) {
			throw( type = arguments.errorType, message = "Must be between #arguments.low# and #arguments.high#.", extendedInfo = arguments.field );
		}

		return number;
	}

	/**
	 * Today's date in the firm's home zone (Sydney), `yyyy-mm-dd`, whatever
	 * zone the server runs in. Used for overdue and reminders.
	 */
	string function today(){
		return dateTimeFormat( now(), "yyyy-mm-dd", variables.DEFAULT_ZONE );
	}

	/**
	 * Where a date stands against today: overdue, today, reminder (inside its
	 * reminder window), upcoming, or finished when it no longer needs doing.
	 */
	string function dueState( required string dueOn, required boolean isOpen, required string today, any remindDaysBefore = "" ){
		if ( !arguments.isOpen ) {
			return "finished";
		}

		if ( compare( arguments.dueOn, arguments.today ) < 0 ) {
			return "overdue";
		}

		if ( compare( arguments.dueOn, arguments.today ) == 0 ) {
			return "today";
		}

		if ( isNumeric( arguments.remindDaysBefore )
			&& compare( dateFormat( dateAdd( "d", -arguments.remindDaysBefore, arguments.dueOn ), "yyyy-mm-dd" ), arguments.today ) <= 0 ) {
			return "reminder";
		}

		return "upcoming";
	}

}
