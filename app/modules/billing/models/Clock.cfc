/**
 * Today's date where the firm works. Billing dates (work done, issued, due)
 * are Sydney calendar days, not the server's.
 */
component singleton {

	variables.ZONE = "Australia/Sydney";

	string function today(){
		return dateTimeFormat( now(), "yyyy-mm-dd", variables.ZONE );
	}

	string function addDays( required string day, required numeric days ){
		return dateFormat( dateAdd( "d", arguments.days, parseDateTime( arguments.day ) ), "yyyy-mm-dd" );
	}

}
