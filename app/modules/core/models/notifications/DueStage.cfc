/**
 * How close a date is, in steps, so that something due once a year is
 * reminded about a few times and not every day.
 *
 * With steps [ 60, 30, 7 ]: nothing until 60 days before, then "60" until 30
 * days before, "30" until 7, "7" up to and on the day, then "overdue". Put
 * the step in a reminder's key and each is emailed once. A run missed on the
 * day itself still finds the step the next day.
 */
component singleton {

	/**
	 * @dueOn yyyy-mm-dd
	 * @today yyyy-mm-dd
	 * @steps Days before, in any order
	 * @return The step reached, "overdue" from the day after, or "" when it is too early
	 */
	string function reached( required string dueOn, required string today, required array steps ){
		var days = daysUntil( arguments.dueOn, arguments.today );

		if ( days < 0 ) {
			return "overdue";
		}

		var nearest = "";

		for ( var step in arguments.steps ) {
			if ( days <= step && ( !len( nearest ) || step < nearest ) ) {
				nearest = step;
			}
		}

		return toString( nearest );
	}

	/** "today", "tomorrow", "in 12 days"; "" for a day already past. */
	string function countdown( required string dueOn, required string today ){
		var days = daysUntil( arguments.dueOn, arguments.today );

		if ( days < 0 ) {
			return "";
		}

		if ( days == 0 ) {
			return "today";
		}

		return days == 1 ? "tomorrow" : "in #days# days";
	}

	/** The last day the widest step reaches, as yyyy-mm-dd. */
	string function horizon( required string today, required array steps ){
		return dateFormat( dateAdd( "d", arrayMax( arguments.steps ), dayOf( arguments.today ) ), "yyyy-mm-dd" );
	}

	private numeric function daysUntil( required string dueOn, required string today ){
		return dateDiff( "d", dayOf( arguments.today ), dayOf( arguments.dueOn ) );
	}

	private date function dayOf( required string isoDay ){
		return createDate( left( arguments.isoDay, 4 ), mid( arguments.isoDay, 6, 2 ), right( arguments.isoDay, 2 ) );
	}

}
