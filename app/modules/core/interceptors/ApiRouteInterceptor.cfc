/**
 * Puts the API's routes into the routing table, in the one window where that
 * is both possible and safe.
 *
 * Modules declare API resources in their own `onLoad`. By `afterAspectsLoad`
 * every module has been through that, so the full set is known.
 *
 * API routes go **above** the application's own, so a broad application route
 * added later can never shadow a module's endpoint.
 */
component extends="coldbox.system.Interceptor" {

	property name="router"   inject="router@coldbox";
	property name="registry" inject="ApiRouteRegistry@core";

	function afterAspectsLoad( event, interceptData ){
		var definitions = registry.buildRoutes();

		if ( !definitions.len() ) {
			return;
		}

		// Build the new routes through the router's own factory, then move them
		// to the front. Registering them directly would append below the
		// catch-all; constructing route structs by hand would couple this to
		// ColdBox's internal shape.
		var before = router.getRoutes().len();

		for ( var definition in definitions ) {
			// One `route()` call per verb, each naming a full
			// `module:Handler.action` event.
			//
			// Not `withModule()`: a route carrying a module is filed in that
			// module's own routing table and matched beneath its entry point —
			// so `/api/v1/<resource>` would not be matched where expected. The event form keeps the route in the application table
			// where the pattern is matched literally.
			//
			// ColdBox merges the repeated pattern into a single route with a
			// verb-to-event map, which is exactly the shape wanted.
			for ( var verb in definition.actions ) {
				router
					.route( definition.pattern )
					.withVerbs( verb )
					.to( definition.module & ":" & definition.handler & "." & definition.actions[ verb ] );
			}
		}

		var all   = router.getRoutes();
		var added = [];
		var rest  = [];

		for ( var i = 1; i <= all.len(); i++ ) {
			if ( i > before ) {
				added.append( all[ i ] );
			} else {
				rest.append( all[ i ] );
			}
		}

		added.append( rest, true );
		router.setRoutes( added );

		log.info( "Registered #added.len() - rest.len()# API routes above the application routes." );
	}

}
