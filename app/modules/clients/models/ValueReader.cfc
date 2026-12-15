/**
 * Small, shared readers for request input in the clients module: a value
 * from a struct that may be missing or null, a date, a date and time. In one
 * place so the services do not each carry a copy of the Adobe workarounds.
 */
component singleton {

	/**
	 * `source[ key ]`, or the fallback when the key is missing or null. A
	 * bracket lookup of a missing key raises on Adobe even with `?:` after it.
	 */
	any function valueOf( required struct source, required string key, any fallback = "" ){
		if ( !structKeyExists( arguments.source, arguments.key ) ) {
			return arguments.fallback;
		}

		var found = arguments.source[ arguments.key ];

		return isNull( found ) ? arguments.fallback : found;
	}

	/**
	 * Trimmed text, or throws `errorType` naming the field.
	 */
	string function readText(
		required any given,
		required string field,
		required numeric max,
		required string errorType,
		boolean mandatory = false
	){
		if ( !isSimpleValue( arguments.given ) ) {
			throw( type = arguments.errorType, message = "Must be text.", extendedInfo = arguments.field );
		}

		var cleaned = trim( arguments.given );

		if ( arguments.mandatory && !len( cleaned ) ) {
			throw( type = arguments.errorType, message = "This field is required.", extendedInfo = arguments.field );
		}

		if ( len( cleaned ) > arguments.max ) {
			throw(
				type         = arguments.errorType,
				message      = "Must be #arguments.max# characters or fewer.",
				extendedInfo = arguments.field
			);
		}

		return cleaned;
	}

	/**
	 * A `yyyy-mm-dd` date that exists, or "" when empty and not mandatory.
	 */
	string function readDate(
		required any given,
		required string field,
		required string errorType,
		boolean mandatory = false
	){
		if ( !isSimpleValue( arguments.given ) ) {
			throw( type = arguments.errorType, message = "Must be a date (yyyy-mm-dd).", extendedInfo = arguments.field );
		}

		var cleaned = trim( arguments.given );

		if ( !len( cleaned ) ) {
			if ( arguments.mandatory ) {
				throw( type = arguments.errorType, message = "This field is required.", extendedInfo = arguments.field );
			}
			return "";
		}

		// Shape first: `isDate()` alone accepts "1/2/26", which reads as a
		// different day in Sydney than in New York.
		if ( !reFind( "^\d{4}-\d{2}-\d{2}$", cleaned ) || !realDay( cleaned ) ) {
			throw( type = arguments.errorType, message = "Must be a real date (yyyy-mm-dd).", extendedInfo = arguments.field );
		}

		return cleaned;
	}

	/**
	 * A `yyyy-mm-dd HH:mm` (or `yyyy-mm-ddTHH:mm[:ss]`) date and time, in the
	 * firm's local time, returned as `yyyy-mm-dd HH:mm:ss`; "" when empty.
	 */
	string function readDateTime(
		required any given,
		required string field,
		required string errorType,
		boolean mandatory = false
	){
		if ( !isSimpleValue( arguments.given ) ) {
			throw( type = arguments.errorType, message = "Must be a date and time (yyyy-mm-dd HH:mm).", extendedInfo = arguments.field );
		}

		var cleaned = trim( arguments.given );

		if ( !len( cleaned ) ) {
			if ( arguments.mandatory ) {
				throw( type = arguments.errorType, message = "This field is required.", extendedInfo = arguments.field );
			}
			return "";
		}

		var parts = reMatch( "^(\d{4}-\d{2}-\d{2})[ T](\d{2}):(\d{2})(:\d{2})?$", cleaned );

		if ( parts.isEmpty() ) {
			throw( type = arguments.errorType, message = "Must be a date and time (yyyy-mm-dd HH:mm).", extendedInfo = arguments.field );
		}

		var dayPart = left( cleaned, 10 );
		var hourNo  = val( mid( cleaned, 12, 2 ) );
		var minuteNo = val( mid( cleaned, 15, 2 ) );

		if ( !realDay( dayPart ) || hourNo > 23 || minuteNo > 59 ) {
			throw( type = arguments.errorType, message = "That date and time does not exist.", extendedInfo = arguments.field );
		}

		return dayPart & " " & mid( cleaned, 12, 5 ) & ":00";
	}

	/** One of the allowed values, lower-cased. */
	string function readChoice(
		required any given,
		required array allowed,
		required string field,
		required string errorType
	){
		var cleaned = isSimpleValue( arguments.given ) ? lCase( trim( arguments.given ) ) : "";

		if ( !arguments.allowed.find( cleaned ) ) {
			throw(
				type         = arguments.errorType,
				message      = "Choose one of: #arguments.allowed.toList( ', ' )#.",
				extendedInfo = arguments.field
			);
		}

		return cleaned;
	}

	/** A positive whole number, or 0 when empty. */
	numeric function readId( required any given, required string field, required string errorType ){
		if ( !isSimpleValue( arguments.given ) ) {
			throw( type = arguments.errorType, message = "Must be an id.", extendedInfo = arguments.field );
		}

		var cleaned = trim( arguments.given );

		if ( !len( cleaned ) || cleaned == "0" ) {
			return 0;
		}

		if ( !reFind( "^[0-9]+$", cleaned ) ) {
			throw( type = arguments.errorType, message = "Must be an id.", extendedInfo = arguments.field );
		}

		return val( cleaned );
	}

	private boolean function realDay( required string isoDay ){
		var parts   = listToArray( arguments.isoDay, "-" );
		var monthNo = val( parts[ 2 ] );
		var dayNo   = val( parts[ 3 ] );

		return monthNo >= 1 && monthNo <= 12 && dayNo >= 1 && dayNo <= daysInMonth( createDate( val( parts[ 1 ] ), monthNo, 1 ) );
	}

}
