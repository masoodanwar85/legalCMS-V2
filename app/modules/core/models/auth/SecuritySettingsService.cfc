/**
 * A firm's sign-in rules, kept as firm settings.
 *
 *     requireTwoStep   everyone must use two-step sign-in (A03.6)
 */
component singleton {

	property name="twoStep" inject="TwoStepService@core";

	variables.ERROR = "Auth.InvalidSetting";

	/** @return { requireTwoStep } */
	struct function getSettings( required numeric firmId ){
		return { "requireTwoStep" : twoStep.isRequired( arguments.firmId ) };
	}

	/**
	 * Only the fields given change.
	 *
	 * @throws Auth.InvalidSetting naming the field.
	 */
	struct function saveSettings( required numeric firmId, required struct input ){
		if ( structKeyExists( arguments.input, "requireTwoStep" ) ) {
			var given = arguments.input.requireTwoStep;

			if ( !isSimpleValue( given ) || !isBoolean( given ) ) {
				throw( type = variables.ERROR, message = "Must be true or false.", extendedInfo = "requireTwoStep" );
			}

			twoStep.setRequired( arguments.firmId, given );
		}

		return getSettings( arguments.firmId );
	}

}
