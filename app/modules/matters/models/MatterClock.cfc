/** Today, and dates that cannot be in the future, where the firm works (Sydney), not where the server is. */
component singleton {

	property name="reader" inject="ValueReader@clients";

	variables.ZONE = "Australia/Sydney";

	string function today(){
		return dateTimeFormat( now(), "yyyy-mm-dd", variables.ZONE );
	}

	/** A required `yyyy-mm-dd` day that has come, for something that already happened. */
	string function readPastDay( required any given, required string field, required string errorType ){
		var day = reader.readDate( arguments.given, arguments.field, arguments.errorType, true );

		if ( compare( day, today() ) > 0 ) {
			throw( type = arguments.errorType, message = "Cannot be in the future.", extendedInfo = arguments.field );
		}

		return day;
	}

}
