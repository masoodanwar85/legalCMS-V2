/**
 * Where feature modules add their own checks to `GET /api/v1/health`. Core
 * cannot depend on a module to ask it, so a module registers from `onLoad`:
 *
 *     wirebox.getInstance( "HealthRegistry@core" ).registerCheck( "malwareScanner", () => scanner.health() );
 *
 * A check returns one word: `ok`, or what is wrong (`not_configured`,
 * `not_answering`). It must be cheap, or cache its answer: the endpoint needs
 * no sign-in.
 */
component singleton {

	variables.checks = {};

	function registerCheck( required string name, required any check ){
		variables.checks[ arguments.name ] = arguments.check;

		return this;
	}

	/** @return { name : status }; a check that throws reads as `failed`. */
	struct function run(){
		var out = {};

		for ( var name in variables.checks ) {
			var check = variables.checks[ name ];

			try {
				out[ name ] = check();
			} catch ( any e ) {
				out[ name ] = "failed";
			}
		}

		return out;
	}

}
