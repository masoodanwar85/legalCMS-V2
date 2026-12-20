/**
 * Retention periods (plan D04): how long the firm keeps a closed file.
 *
 * - **The firm sets every period, and says where it comes from.** None is
 *   built in: how long the law requires has not been verified for this product.
 * - One rule for each matter type that needs its own, and one for the rest.
 *   A rule is a number of years from closing, or permanent.
 * - **Worked out, never stored.** Changing a rule, or a matter's type, moves
 *   the date of every file it covers, including those already closed.
 * - **Nothing is destroyed.** A file past its period is listed for a person
 *   to look at. Disposal is not built.
 */
component singleton {

	property name="rules"       inject="RetentionRuleRepository@matters";
	property name="holds"       inject="LegalHoldService@matters";
	property name="walls"       inject="MatterAccessService@matters";
	property name="clock"       inject="MatterClock@matters";
	property name="matterTypes" inject="MatterTypeRepository@setup";
	property name="reader"      inject="ValueReader@clients";

	variables.ERROR  = "Matters.InvalidRetention";
	variables.STATES = [ "held", "ended", "keeping", "permanent", "no_period" ];

	/* ---------------------------------------------------------------- rules */

	array function listRules( required numeric firmId ){
		return variables.rules.listForFirm( arguments.firmId );
	}

	struct function getRule( required numeric firmId, required numeric id ){
		return arguments.id > 0 ? variables.rules.findInFirm( arguments.firmId, arguments.id ) : {};
	}

	/** @input matterTypeId? (none: every other matter), years or permanent, source */
	struct function createRule( required numeric firmId, required struct input ){
		var typeId = reader.readId( reader.valueOf( arguments.input, "matterTypeId" ), "matterTypeId", variables.ERROR );
		var data   = readPeriod( arguments.input );

		if ( typeId > 0 && variables.matterTypes.findInFirm( arguments.firmId, typeId ).isEmpty() ) {
			throw( type = variables.ERROR, message = "Choose a matter type of this firm.", extendedInfo = "matterTypeId" );
		}

		data[ "matterTypeId" ] = typeId;

		return variables.rules.insert( arguments.firmId, data );
	}

	/** @input years or permanent, source. The matter type is fixed. */
	struct function updateRule( required numeric firmId, required numeric id, required numeric version, required struct input ){
		return variables.rules.updateInFirm( arguments.firmId, arguments.id, arguments.version, readPeriod( arguments.input ) );
	}

	function deleteRule( required numeric firmId, required numeric id ){
		variables.rules.deleteInFirm( arguments.firmId, arguments.id );

		return this;
	}

	/* ---------------------------------------------------------------- files */

	numeric function count( required numeric firmId, required struct user, required struct input ){
		return variables.rules.countRecords( arguments.firmId, val( arguments.user.id ), variables.clock.today(), readFilters( arguments.input ) );
	}

	/** Closed files and held matters, the earliest date first. @input state? */
	array function list( required numeric firmId, required struct user, required struct input, numeric limit = 25, numeric offset = 0 ){
		return variables.rules.records(
			arguments.firmId,
			val( arguments.user.id ),
			variables.clock.today(),
			readFilters( arguments.input ),
			arguments.limit,
			arguments.offset
		);
	}

	/** Where one matter stands, with its `holds`. */
	struct function forMatter( required numeric firmId, required struct user, required numeric matterId ){
		variables.walls.requireVisible( arguments.firmId, arguments.user, arguments.matterId );

		var found = variables.rules.records(
			arguments.firmId,
			val( arguments.user.id ),
			variables.clock.today(),
			{ matterId : arguments.matterId, state : "" }
		)[ 1 ];

		found[ "holds" ] = variables.holds.forMatter( arguments.firmId, arguments.user, arguments.matterId );

		return found;
	}

	/* ----------------------------------------------------------- internals */

	private struct function readFilters( required struct input ){
		var state = reader.valueOf( arguments.input, "state" );

		return {
			matterId : 0,
			state    : isSimpleValue( state ) && !len( state ) ? "" : reader.readChoice( state, variables.STATES, "state", variables.ERROR )
		};
	}

	/** Both or neither is refused, so a period left blank by mistake is never read as permanent. */
	private struct function readPeriod( required struct input ){
		var years     = reader.readText( reader.valueOf( arguments.input, "years" ), "years", 10, variables.ERROR );
		var given     = reader.valueOf( arguments.input, "permanent", false );
		var permanent = isBoolean( given ) && given;

		if ( permanent == ( len( years ) > 0 ) ) {
			throw( type = variables.ERROR, message = "Enter a number of years, or choose permanent.", extendedInfo = "years" );
		}

		if ( !permanent && ( !reFind( "^[0-9]{1,3}$", years ) || val( years ) < 1 || val( years ) > 100 ) ) {
			throw( type = variables.ERROR, message = "Enter a whole number of years, from 1 to 100.", extendedInfo = "years" );
		}

		return {
			"years"  : years,
			"source" : reader.readText( reader.valueOf( arguments.input, "source" ), "source", 500, variables.ERROR, true )
		};
	}

}
