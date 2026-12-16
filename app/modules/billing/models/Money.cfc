/**
 * Arithmetic on amounts of money, exactly.
 *
 * Amounts travel as text with two decimals ("1234.50") and are worked on as
 * java.math.BigDecimal, never as a CFML number, which is a double: 0.1 + 0.2
 * is not 0.3 in a double, and a ledger cannot be out by a cent. Every result
 * is rounded to cents, half-up.
 */
component singleton {

	variables.MAX = "999999999.99";

	/**
	 * Read an amount someone typed.
	 *
	 * @allowZero     Accept 0.00.
	 * @allowNegative Accept a minus sign (a write-down).
	 *
	 * @throws errorType (field in extendedInfo) when it is not an amount of
	 *         money: more than two decimals, letters, a thousands separator,
	 *         too large, or zero or negative when not allowed.
	 */
	string function read(
		required any given,
		required string field,
		required string errorType,
		boolean allowZero     = false,
		boolean allowNegative = false
	){
		var typed = isSimpleValue( arguments.given ) ? trim( toString( arguments.given ) ) : "";

		if ( !reFind( "^-?[0-9]{1,9}(\.[0-9]{1,2})?$", typed ) ) {
			throw( type = arguments.errorType, message = "Enter an amount in dollars and cents, such as 1250.00.", extendedInfo = arguments.field );
		}

		var amount = big( typed );

		if ( amount.signum() < 0 && !arguments.allowNegative ) {
			throw( type = arguments.errorType, message = "The amount cannot be negative.", extendedInfo = arguments.field );
		}

		if ( amount.signum() == 0 && !arguments.allowZero ) {
			throw( type = arguments.errorType, message = "The amount must be more than zero.", extendedInfo = arguments.field );
		}

		// Not `amount.abs()`: Adobe CF sends `.abs()` on any number, a
		// BigDecimal included, to its own abs() and returns a double.
		if ( amount.compareTo( big( variables.MAX ) ) > 0 || amount.compareTo( big( "-" & variables.MAX ) ) < 0 ) {
			throw( type = arguments.errorType, message = "The amount is too large.", extendedInfo = arguments.field );
		}

		return text( amount );
	}

	string function add( required any a, required any b ){
		return text( big( arguments.a ).add( big( arguments.b ) ) );
	}

	string function subtract( required any a, required any b ){
		return text( big( arguments.a ).subtract( big( arguments.b ) ) );
	}

	string function sum( required array amounts ){
		var total = big( 0 );

		for ( var amount in arguments.amounts ) {
			total = total.add( big( amount ) );
		}

		return text( total );
	}

	/** -1, 0 or 1, as a is less than, equal to or more than b. */
	numeric function compareAmounts( required any a, required any b ){
		return big( arguments.a ).compareTo( big( arguments.b ) );
	}

	boolean function isZero( required any amount ){
		return big( arguments.amount ).signum() == 0;
	}

	/** What time costs: the hourly rate for these minutes, to the cent. */
	string function forMinutes( required any hourlyRate, required numeric minutes ){
		return text(
			big( arguments.hourlyRate )
				.multiply( big( int( arguments.minutes ) ) )
				.divide( big( 60 ), javacast( "int", 2 ), halfUp() )
		);
	}

	/**
	 * GST on an amount exclusive of it, at a percentage rate ("10" for 10%).
	 */
	string function gstOn( required any amountExGst, required any ratePercent ){
		return text(
			big( arguments.amountExGst )
				.multiply( big( arguments.ratePercent ) )
				.divide( big( 100 ), javacast( "int", 2 ), halfUp() )
		);
	}

	/**
	 * The share of `part` that `whole` would give `of`: a credit note's GST is
	 * the invoice's GST in the same proportion as the credit is to its total.
	 */
	string function proportion( required any of, required any part, required any whole ){
		if ( big( arguments.whole ).signum() == 0 ) {
			return "0.00";
		}

		return text(
			big( arguments.of )
				.multiply( big( arguments.part ) )
				.divide( big( arguments.whole ), javacast( "int", 2 ), halfUp() )
		);
	}

	/* ----------------------------------------------------------- internals */

	private any function big( required any value ){
		var given = toString( arguments.value );

		return createObject( "java", "java.math.BigDecimal" ).init( javacast( "string", len( given ) ? given : "0" ) );
	}

	private string function text( required any amount ){
		return arguments.amount.setScale( javacast( "int", 2 ), halfUp() ).toPlainString();
	}

	private any function halfUp(){
		return createObject( "java", "java.math.RoundingMode" ).HALF_UP;
	}

}
