/**
 * Writes a request body as JSON, with each value's type taken from the
 * value itself rather than guessed from its text.
 *
 * Not `serializeJSON()`: ACF may write a string that looks like a number or
 * a boolean ("2024", "yes") as one, and a prompt or a model id that changes
 * type on the way out is a request the provider refuses, or worse, reads
 * differently. Here a CFML string is always a JSON string; a number is a
 * number only when it is one (pass counts through `javacast( "int", ... )`),
 * and a boolean only through `javacast( "boolean", ... )`: ACF keeps a bare
 * `true` in a struct literal as the string "true".
 */
component singleton {

	string function encode( required any value ){
		if ( isStruct( arguments.value ) ) {
			var parts = [];

			for ( var key in arguments.value ) {
				// A null member (structKeyExists is false for one on ACF) is left out.
				if ( !structKeyExists( arguments.value, key ) ) {
					continue;
				}
				parts.append( text( key ) & ":" & encode( arguments.value[ key ] ) );
			}

			return "{" & parts.toList( "," ) & "}";
		}

		if ( isArray( arguments.value ) ) {
			var items = [];

			for ( var item in arguments.value ) {
				items.append( encode( item ) );
			}

			return "[" & items.toList( "," ) & "]";
		}

		var className = arguments.value.getClass().getName();

		if ( className == "java.lang.Boolean" ) {
			return arguments.value ? "true" : "false";
		}

		if ( listFind( "java.lang.Integer,java.lang.Long,java.lang.Short", className ) ) {
			return toString( arguments.value );
		}

		if ( listFind( "java.lang.Double,java.lang.Float,java.math.BigDecimal", className ) ) {
			return createObject( "java", "java.math.BigDecimal" ).init( toString( arguments.value ) ).stripTrailingZeros().toPlainString();
		}

		return text( toString( arguments.value ) );
	}

	/**
	 * A JSON string literal, every control character escaped. The same
	 * replacements as the firm export's `jsonText()`, which are proven on ACF.
	 */
	string function text( required string value ){
		var out = replace( arguments.value, "\", "\\", "all" );

		out = replace( out, """", "\""", "all" );
		out = replace( out, chr( 13 ), "\r", "all" );
		out = replace( out, chr( 10 ), "\n", "all" );
		out = replace( out, chr( 9 ), "\t", "all" );
		// NUL is dropped: ACF's chr( 0 ) is not a character to search for.
		out = reReplace( out, "\x00", "", "all" );

		for ( var code = 1; code <= 31; code++ ) {
			if ( code != 9 && code != 10 && code != 13 ) {
				out = replace( out, chr( code ), "\u" & right( "000" & formatBaseN( code, 16 ), 4 ), "all" );
			}
		}

		return """" & out & """";
	}

}
