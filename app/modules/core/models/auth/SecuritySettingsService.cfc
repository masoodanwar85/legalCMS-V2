/**
 * A firm's sign-in rules, kept as firm settings.
 *
 *     requireTwoStep   everyone must use two-step sign-in (A03.6)
 *     idleMinutes      a sign-in unused this long is ended (A03.7)
 */
component singleton {

	property name="twoStep" inject="TwoStepService@core";
	property name="firms"   inject="FirmService@core";

	variables.ERROR = "Auth.InvalidSetting";
	variables.IDLE  = { key : "security.idle_minutes", default : 30, min : 5, max : 240 };

	/** @return { requireTwoStep, idleMinutes, idleRange } */
	struct function getSettings( required numeric firmId ){
		return {
			"requireTwoStep" : twoStep.isRequired( arguments.firmId ),
			"idleMinutes"    : javacast( "int", getIdleMinutes( arguments.firmId ) ),
			"idleRange"      : { "min" : javacast( "int", variables.IDLE.min ), "max" : javacast( "int", variables.IDLE.max ) }
		};
	}

	/**
	 * Minutes a sign-in may go unused. A stored value outside the range (an
	 * old row, a hand edit) reads as the default, never as "no limit".
	 */
	numeric function getIdleMinutes( required numeric firmId ){
		var stored = firms.getSetting( arguments.firmId, variables.IDLE.key );

		if ( isValid( "integer", stored ) && stored >= variables.IDLE.min && stored <= variables.IDLE.max ) {
			return int( stored );
		}

		return variables.IDLE.default;
	}

	/**
	 * Only the fields given change.
	 *
	 * @throws Auth.InvalidSetting naming the field.
	 */
	struct function saveSettings( required numeric firmId, required struct input ){
		var hasTwoStep = structKeyExists( arguments.input, "requireTwoStep" );
		var hasIdle    = structKeyExists( arguments.input, "idleMinutes" );

		// Both checked before either is written, so a refusal changes nothing.
		if ( hasTwoStep && ( !isSimpleValue( arguments.input.requireTwoStep ) || !isBoolean( arguments.input.requireTwoStep ) ) ) {
			throw( type = variables.ERROR, message = "Must be true or false.", extendedInfo = "requireTwoStep" );
		}

		if ( hasIdle ) {
			var minutes = arguments.input.idleMinutes;

			if ( !isSimpleValue( minutes ) || !isValid( "integer", minutes ) || minutes < variables.IDLE.min || minutes > variables.IDLE.max ) {
				throw(
					type         = variables.ERROR,
					message      = "Must be a whole number of minutes from #variables.IDLE.min# to #variables.IDLE.max#.",
					extendedInfo = "idleMinutes"
				);
			}
		}

		if ( hasTwoStep ) {
			twoStep.setRequired( arguments.firmId, arguments.input.requireTwoStep );
		}

		if ( hasIdle ) {
			firms.setSetting( arguments.firmId, variables.IDLE.key, int( arguments.input.idleMinutes ) );
		}

		return getSettings( arguments.firmId );
	}

}
