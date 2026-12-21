/**
 * The resources the API serves, declared by the modules that own them.
 *
 * A module cannot simply add `/api/v1/pages` to its own `routes` array: module
 * routes are relative to the module's entry point, and Pages lives at
 * `admin/pages`. Nor can it push a route onto the application router in
 * `onLoad`, because that appends *below* the public catch-all, where nothing
 * will ever reach it.
 *
 * So a module declares a **resource** and Core builds the routes:
 *
 *     wirebox.getInstance( "ApiRouteRegistry@core" )
 *            .resource( name = "pages", module = "pages", handler = "Api" );
 *
 * which produces the conventional set:
 *
 *     GET    /api/v1/pages              -> index
 *     POST   /api/v1/pages              -> create
 *     GET    /api/v1/pages/:id          -> show
 *     PATCH  /api/v1/pages/:id          -> update
 *     PUT    /api/v1/pages/:id          -> update
 *     DELETE /api/v1/pages/:id          -> remove
 *
 * A module may name extra **member actions** for the things REST has no verb
 * for, and they become `POST /api/v1/pages/:id/<action>`:
 *
 *     .resource( name = "pages", module = "pages", memberActions = "publish,unpublish" )
 *
 * A URL segment that is not a valid method name maps to one with a colon:
 * `memberActions = "reset-two-step:resetTwoStep"`.
 *
 * Named explicitly rather than routed from a `:action` placeholder in the URL.
 * A placeholder would let a caller name *any* public method on the handler and
 * have the framework invoke it — including inherited ones — which turns a
 * routing convenience into a way to reach code nobody meant to expose.
 *
 * And **collection actions**, for the things that act on the resource rather
 * than on one of its members, which become `POST /api/v1/<name>/<action>`:
 *
 *     .resource( name = "seo-audits", module = "seoaudit", collectionActions = "page" )
 *
 * Declared above `/:id` for the same reason member actions are: otherwise
 * `/seo-audits/page` is read as a run whose id is "page".
 *
 * And **singular resources**, for a thing there is exactly one of per firm,
 * which have no id in the URL:
 *
 *     .resource( name = "firm", module = "core", handler = "FirmApi", singular = true )
 *
 *     GET    /api/v1/firm   -> show
 *     PATCH  /api/v1/firm   -> update
 *     PUT    /api/v1/firm   -> update
 *
 * The conventions are Core's so that two modules cannot disagree about what a
 * collection URL looks like, which is the sort of inconsistency an API is
 * judged on and can never fix afterwards.
 */
component singleton accessors="true" {

	property name="log" inject="logbox:logger:{this}";

	this.PREFIX = "/api/v1";

	function init(){
		variables.resources = [];
		return this;
	}

	/**
	 * @name    The collection segment, e.g. `pages`.
	 * @module  The owning module.
	 * @handler The handler within it.
	 * @only     Optionally restrict which actions are exposed, e.g. "index,show"
	 *           for a read-only resource.
	 * @singular One per firm: show and update on the bare name, no `:id`.
	 */
	function resource(
		required string name,
		required string module,
		string handler           = "Api",
		string only              = "",
		string memberActions     = "",
		string collectionActions = "",
		boolean singular         = false
	){
		var segment = lCase( trim( arguments.name ) );

		for ( var existing in variables.resources ) {
			if ( existing.name == segment ) {
				throw(
					type    = "Api.ResourceAlreadyRegistered",
					message = "[#segment#] is already served by the [#existing.module#] module."
				);
			}
		}

		variables.resources.append( {
			"name"              : segment,
			"module"            : arguments.module,
			"handler"           : arguments.handler,
			"only"              : arguments.only,
			"memberActions"     : arguments.memberActions,
			"collectionActions" : arguments.collectionActions,
			"singular"          : arguments.singular
		} );

		return this;
	}

	function unregister( required string name ){
		var segment = lCase( trim( arguments.name ) );

		variables.resources = variables.resources.filter( ( r ) => r.name != segment );

		return this;
	}

	array function getResources(){
		return variables.resources;
	}

	/**
	 * The route definitions to hand the router, most specific first.
	 *
	 * Returned as data rather than registered here, so the thing that knows
	 * *when* it is safe to touch the routing table stays in one place.
	 */
	/**
	 * The route definitions to hand the router, most specific first.
	 *
	 * **One entry per pattern**, carrying a verb-to-action map. ColdBox merges
	 * routes that share a pattern, so registering `/pages/:id` once for GET and
	 * again for DELETE does not produce two routes — it produces one with both
	 * verbs and no action at all, which matches every request and dispatches
	 * none of them.
	 *
	 * Returned as data rather than registered here, so the thing that knows
	 * *when* it is safe to touch the routing table stays in one place.
	 */
	array function buildRoutes(){
		var routes = [];

		for ( var res in variables.resources ) {
			var base = this.PREFIX & "/" & res.name;

			if ( structKeyExists( res, "singular" ) && res.singular ) {
				var single = allowed( { "GET" : "show", "PATCH" : "update", "PUT" : "update" }, res.only );

				if ( !single.isEmpty() ) {
					routes.append( {
						pattern : base,
						module  : res.module,
						handler : res.handler,
						actions : single
					} );
				}

				continue;
			}

			// Member actions first. A member route must be declared above
			// `/:id`, or `/pages/12/publish` is read as a page whose id is
			// "12/publish".
			for ( var member in listToArray( res.memberActions ) ) {
				var name = trim( member );

				routes.append( {
					pattern : base & "/" & ":id/" & trim( listFirst( name, ":" ) ),
					module  : res.module,
					handler : res.handler,
					actions : { "POST" : trim( listLast( name, ":" ) ) }
				} );
			}

			// And collection actions, which must also sit above `/:id` — or
			// `/seo-audits/page` matches it, and the handler is asked for a run
			// whose id is "page".
			for ( var collectionAction in listToArray( res.collectionActions ?: "" ) ) {
				var actionName = trim( collectionAction );

				routes.append( {
					pattern : base & "/" & actionName,
					module  : res.module,
					handler : res.handler,
					actions : { "POST" : actionName }
				} );
			}

			var member = {
				"GET"    : "show",
				"PATCH"  : "update",
				"PUT"    : "update",
				"DELETE" : "remove"
			};

			var collection = {
				"GET"  : "index",
				"POST" : "create"
			};

			var memberActions     = allowed( member, res.only );
			var collectionActions = allowed( collection, res.only );

			if ( !memberActions.isEmpty() ) {
				routes.append( {
					pattern : base & "/:id",
					module  : res.module,
					handler : res.handler,
					actions : memberActions
				} );
			}

			if ( !collectionActions.isEmpty() ) {
				routes.append( {
					pattern : base,
					module  : res.module,
					handler : res.handler,
					actions : collectionActions
				} );
			}
		}

		return routes;
	}

	/**
	 * Drop the verbs a resource did not ask for, so `only = "index,show"`
	 * produces a genuinely read-only resource rather than one that merely does
	 * not advertise its writes.
	 */
	private struct function allowed( required struct map, string only = "" ){
		if ( !len( trim( arguments.only ) ) ) {
			return arguments.map;
		}

		var kept = {};

		for ( var verb in arguments.map ) {
			if ( listFindNoCase( arguments.only, arguments.map[ verb ] ) ) {
				kept[ verb ] = arguments.map[ verb ];
			}
		}

		return kept;
	}

}
