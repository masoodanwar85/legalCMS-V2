/**
 * The request boundary for the REST API.
 *
 * Every request carries a bearer token (the Vue app's sign-in token or an
 * integration token), needs no CSRF protection (nothing is sent automatically,
 * so nothing can be forged), renders JSON, and is refused with a status code.
 *
 * The rule that matters most is **fail-closed permissions**.
 * A handler declares what each action needs, and an action with no entry and no
 * `$every` fallback is refused. Forgetting to declare a permission must never
 * be the same as declaring it public.
 *
 *     variables.permissions = {
 *         "index"  : "matters.view",
 *         "create" : "matters.create",
 *         "$every" : "matters.view",
 *         "me"     : "$authenticated"   // any valid token
 *     };
 *
 * ## The same permissions as the admin
 *
 * An API request is authorised against `matters.view`, not `api.matters.read`.
 * A parallel permission set is how an installation ends up with an API that
 * can do things the UI refuses, and nobody notices until it is used.
 *
 * ## One error shape
 *
 * Every failure looks the same, so a client can handle errors generically:
 *
 *     { "error" : { "code" : "forbidden", "message" : "..." } }
 *
 * A refusal about particular fields adds `fieldErrors`, so a form can put each
 * message beside its own input instead of in one banner at the top:
 *
 *     { "error" : { "code" : "invalid", "message" : "...",
 *                   "fieldErrors" : { "email" : "...", "name" : "..." } } }
 *
 * and every success is wrapped, so adding pagination to a collection later does
 * not change the shape of the response:
 *
 *     { "data" : ..., "meta" : { ... } }
 *
 * ## Every write is logged
 *
 * A handler that changes something calls `recordChange()` with a before and an
 * after snapshot, and the entry lands in `api_change_log`. A legal system has
 * to be able to say who changed what and when, whether it was a person in the
 * Vue app or an integration holding a token. See `ChangeLogService` for what is deliberately not recorded.
 */
component extends="coldbox.system.EventHandler" {

	property name="apiTokens"     inject="ApiTokenService@core";
	property name="authorization" inject="AuthorizationService@core";
	property name="tenantContext" inject="TenantContext@core";
	property name="paginator"     inject="Paginator@core";
	property name="changeLog"     inject="ChangeLogService@core";
	property name="log"           inject="logbox:logger:{this}";

	// Actions reachable without a token.
	variables.publicActions = "";

	// action -> permission slug. `$every` is the fallback.
	variables.permissions = {};

	function preHandler( event, rc, prc, action, eventArguments ){
		event.noLayout();

		// Every response is JSON, including the refusals below.
		event.setHTTPHeader( name = "Content-Type", value = "application/json; charset=utf-8" );

		// An API response is per-token and must never be cached by a shared
		// proxy: one client's data reaching another's request is the worst
		// failure this layer can have.
		event.setHTTPHeader( name = "Cache-Control", value = "no-store, private" );
		event.setHTTPHeader( name = "X-Content-Type-Options", value = "nosniff" );

		if ( !tenantContext.hasCurrentTenant() ) {
			return fail( event, 404, "unknown_firm", "No firm is served at this address." );
		}

		prc.currentFirm = tenantContext.getCurrentTenant();

		if ( !readBody( event, rc ) ) {
			return fail( event, 400, "malformed_body", "The request body is not valid JSON." );
		}

		if ( listFindNoCase( variables.publicActions, arguments.action ) ) {
			return;
		}

		var presented = bearerToken( event );

		if ( !len( presented ) ) {
			// `WWW-Authenticate` is what tells a client *how* to authenticate,
			// and is the part of a 401 that is most often left out.
			event.setHTTPHeader( name = "WWW-Authenticate", value = "Bearer realm=""api""" );

			return fail( event, 401, "unauthenticated", "This endpoint needs a bearer token." );
		}

		var resolved = apiTokens.resolve( presented );

		if ( isNull( resolved ) ) {
			event.setHTTPHeader( name = "WWW-Authenticate", value = "Bearer realm=""api""" );

			// One message for every reason: no such token, revoked, expired,
			// user deactivated, firm suspended. A client that can tell those
			// apart can enumerate them.
			return fail( event, 401, "unauthenticated", "That token is not valid." );
		}

		// A token is bound to the firm it was issued for. Presenting it against
		// another tenant's domain is refused even though the token itself is
		// perfectly good — which is the whole point of binding it.
		if ( resolved.token.getFirmId() != prc.currentFirm.getId() ) {
			return fail( event, 403, "wrong_firm", "That token belongs to a different firm." );
		}

		prc.currentUser  = resolved.user;
		prc.currentToken = resolved.token;

		var required = requiredPermission( arguments.action );

		if ( !len( required ) ) {
			// Fail closed. An action nobody declared a permission for is a bug,
			// and the safe reading of a bug is "refuse".
			return fail( event, 403, "forbidden", "This endpoint is not available." );
		}

		// Declared, but satisfied by any valid token for this firm: who am I,
		// sign out. Still explicit, so forgetting to declare stays a refusal.
		if ( required == "$authenticated" ) {
			return;
		}

		if ( !authorization.can( prc.currentUser, required, prc.currentFirm.getId() ) ) {
			return fail( event, 403, "forbidden", "Your token does not carry the [#required#] permission." );
		}
	}

	/* ------------------------------------------------------------- helpers */

	/**
	 * A successful response.
	 *
	 * @data The payload — a struct for one thing, an array for a collection.
	 * @meta Pagination and anything else about the response rather than in it.
	 */
	function respond( event, any data, struct meta = {}, numeric statusCode = 200 ){
		var body = { "data" : arguments.data };

		if ( !arguments.meta.isEmpty() ) {
			body[ "meta" ] = arguments.meta;
		}

		event.renderData( type = "json", data = body, statusCode = arguments.statusCode );

		return;
	}

	/**
	 * A paged collection, with the `meta` block a client needs to walk it.
	 */
	function respondPaged( event, required array items, required struct page ){
		return respond(
			event = arguments.event,
			data  = arguments.items,
			// javacast to int: Adobe ColdFusion serialises CFML numbers as
			// doubles, so `1` would reach the client as `1.0`.
			meta  = {
				"page"       : javacast( "int", arguments.page.page ),
				"perPage"    : javacast( "int", arguments.page.perPage ),
				"total"      : javacast( "int", arguments.page.total ),
				"totalPages" : javacast( "int", arguments.page.totalPages ),
				"hasNext"    : arguments.page.hasNext
			}
		);
	}

	/**
	 * A failure, in the one shape every client can rely on.
	 *
	 * @fieldErrors field name -> message, for a refusal a form can attach to
	 *              its inputs. Left out of the body when empty.
	 */
	function fail(
		event,
		numeric statusCode,
		required string code,
		required string message,
		struct fieldErrors = {}
	){
		var error = { "code" : arguments.code, "message" : arguments.message };

		if ( !arguments.fieldErrors.isEmpty() ) {
			error[ "fieldErrors" ] = arguments.fieldErrors;
		}

		event.renderData(
			type       = "json",
			statusCode = arguments.statusCode,
			data       = { "error" : error }
		);

		// Stops the action running. In myCFCMS `noExecution()` alone left the
		// protected action's output in the response, so the event is overridden
		// to a handler that renders nothing.
		event.overrideEvent( "core:Api.refused" );

		return;
	}

	/**
	 * Turn an exception from a service into a response.
	 *
	 * Services throw typed errors — `Auth.UserNotFound`, `Tenancy.InvalidDomain` —
	 * and this maps the shape of the type onto a status code so every handler
	 * does not repeat the same `switch`.
	 */
	function failFromException( event, required any exception ){
		var type    = arguments.exception.type ?: "";
		var suffix  = listLast( type, "." );
		var message = arguments.exception.message ?: "Something went wrong.";

		// A service names the field a refusal is about in `extendedInfo`:
		//     throw( type = "Auth.InvalidUser", message = "...", extendedInfo = "email" );
		// Only a bare field name is trusted; anything else is not passed on.
		var fields = {};
		var field  = arguments.exception.extendedInfo ?: "";

		if ( isSimpleValue( field ) && reFind( "^[a-zA-Z][a-zA-Z0-9]*$", field ) ) {
			fields[ field ] = message;
		}

		if ( reFindNoCase( "NotFound$", suffix ) ) {
			return fail( arguments.event, 404, "not_found", message );
		}

		if ( reFindNoCase( "Forbidden$", suffix ) ) {
			// Has the permission, but the rule refuses this particular target.
			return fail( arguments.event, 403, "forbidden", message );
		}

		if ( reFindNoCase( "Stale$", suffix ) ) {
			// Someone saved this record after the caller read it. Distinct from
			// `conflict` so a client can offer "reload" rather than "try again".
			return fail( arguments.event, 409, "stale", message );
		}

		if ( reFindNoCase( "(AlreadyExists|Exists|Taken|HasChildren|InUse)$", suffix ) ) {
			// The request was well-formed and refused because of the state of
			// the data — deleting a client that still has matters, reusing a
			// slug. That is a 409, not a 500 and not a validation error.
			return fail( arguments.event, 409, "conflict", message, fields );
		}

		if ( reFindNoCase( "^(Invalid|CrossTenant|Circular|TooDeep|Unusable|Weak)", suffix ) ) {
			return fail( arguments.event, 422, "invalid", message, fields );
		}

		// Anything unrecognised is a 500, and the message is *not* passed on:
		// an unexpected exception's text is written for a log, and may name a
		// table, a file path or a query.
		log.error( "Unhandled API exception [#type#]: #message#", arguments.exception );

		return fail( arguments.event, 500, "server_error", "The request could not be completed." );
	}

	/**
	 * Record a change in the API change log.
	 *
	 * Here rather than in each handler so the firm, the user and the token are
	 * read from `prc` once: a handler that had to assemble those itself would
	 * eventually get one of them wrong, and an audit entry attributed to the
	 * wrong token is worse than none.
	 *
	 *     recordChange( prc, "update", "user", user.getId(), was, user.getMemento() );
	 *
	 * Called **after** the change has succeeded, and it never throws — by then
	 * the change exists, and refusing the response would tell the client the
	 * change did not happen when it did. A financial posting is logged by its
	 * service instead, through `auditor()`.
	 *
	 * @before The resource as it was. Empty for a create.
	 * @after  The resource as it now is. Empty for a delete.
	 * @strict Throw when the entry cannot be written.
	 */
	function recordChange(
		required struct prc,
		required string action,
		required string resourceType,
		numeric resourceId = 0,
		struct before      = {},
		struct after       = {},
		boolean strict     = false
	){
		changeLog.record(
			firmId       = arguments.prc.currentFirm.getId(),
			action       = arguments.action,
			resourceType = arguments.resourceType,
			resourceId   = arguments.resourceId,
			// `structKeyExists`, not `isNull`: on Adobe, `isNull` of a missing
			// struct key raises rather than answering true.
			userId       = structKeyExists( arguments.prc, "currentUser" ) ? arguments.prc.currentUser.getId() : 0,
			tokenId      = structKeyExists( arguments.prc, "currentToken" ) ? arguments.prc.currentToken.getId() : 0,
			before       = arguments.before,
			after        = arguments.after,
			strict       = arguments.strict
		);

		return this;
	}

	/**
	 * The change log as a closure, for a service that writes a financial
	 * posting: it calls `audit( action, resourceType, resourceId, before, after )`
	 * inside the posting's transaction. It throws when the entry cannot be
	 * written, which rolls the posting back.
	 */
	function auditor( required struct prc ){
		var context = arguments.prc;

		return function( action, resourceType, resourceId, before, after ){
			recordChange( context, arguments.action, arguments.resourceType, arguments.resourceId, arguments.before, arguments.after, true );
		};
	}

	/**
	 * Refuse the request when any of these fields is missing from `rc`.
	 *
	 * Every missing field is reported at once, each in `fieldErrors`, so a
	 * form shows all its problems on the first submit rather than one per try.
	 *
	 *     if ( refuseMissing( event, rc, [ "name", "email" ] ) ) { return; }
	 *
	 * @return true when the request was refused and the action must return.
	 */
	boolean function refuseMissing( event, rc, required array fields ){
		var missing = {};
		// An array alongside the struct, so the message lists the fields in
		// the order the handler named them; struct key order is not defined.
		var names   = [];

		for ( var field in arguments.fields ) {
			if ( !structKeyExists( arguments.rc, field ) ) {
				missing[ field ] = "This field is required.";
				names.append( field );
			}
		}

		if ( names.isEmpty() ) {
			return false;
		}

		var verb = names.len() == 1 ? "is" : "are";

		fail(
			arguments.event,
			422,
			"invalid",
			"[" & names.toList( ", " ) & "] " & verb & " required.",
			missing
		);

		return true;
	}

	/**
	 * Refuse an edit made against an older copy of the record.
	 *
	 * A client sends back the `version` it read. If the record has been saved
	 * since, the edit answers 409 `stale` instead of silently overwriting the
	 * other person's change. The repository repeats the check atomically
	 * (`UPDATE ... WHERE version = ?`), so this early answer is a courtesy and
	 * the database is the guarantee.
	 *
	 * Optional for now: a request with no `version` is applied as before, so
	 * existing integrations keep working. The Vue app always sends it.
	 *
	 *     if ( refuseIfStale( event, rc, user.getVersion() ) ) { return; }
	 *
	 * @return true when the request was refused and the action must return.
	 */
	boolean function refuseIfStale( event, rc, required numeric currentVersion ){
		if ( !structKeyExists( arguments.rc, "version" ) ) {
			return false;
		}

		if ( isSimpleValue( arguments.rc.version ) && isNumeric( arguments.rc.version ) ) {
			if ( val( arguments.rc.version ) == arguments.currentVersion ) {
				return false;
			}

			fail(
				arguments.event,
				409,
				"stale",
				"Someone else changed this since you opened it. Reload it and make your change again."
			);

			return true;
		}

		fail( arguments.event, 422, "invalid", "[version] must be a number.", { "version" : "Must be a number." } );

		return true;
	}

	/**
	 * Read pagination from the query string, capped by Paginator.
	 */
	struct function readPage( rc, required numeric total, numeric perPage = 25 ){
		return paginator.paginate(
			total   = arguments.total,
			page    = paginator.readPage( arguments.rc.page ?: 1 ),
			perPage = val( arguments.rc.perPage ?: 0 ) ? val( arguments.rc.perPage ) : arguments.perPage
		);
	}

	/* ----------------------------------------------------------- internals */

	/**
	 * The bearer token, or an empty string.
	 *
	 * Header only. A token in a query string ends up in access logs, proxy
	 * logs, browser history and `Referer` headers — which is why the API does
	 * not accept one there however convenient it would be.
	 */
	/**
	 * Merge the request body into `rc`.
	 *
	 * Two reasons this has to exist rather than being left to the framework:
	 *
	 *   1. **JSON.** A REST client sends `application/json`, and ColdFusion
	 *      does not unpack that into a scope — the body is just a string.
	 *   2. **PUT and PATCH.** ColdFusion populates the FORM scope for a POST
	 *      only. A form-encoded `PATCH` therefore arrives with an empty `rc`,
	 *      and an update silently changes nothing while answering `200` — which
	 *      is exactly what it did before this was written.
	 *
	 * Values already in `rc` win, so a path parameter like `:id` cannot be
	 * overwritten by a body claiming a different one.
	 *
	 * @return false when the body claimed to be JSON and was not.
	 */
	private boolean function readBody( event, rc ){
		var raw = arguments.event.getHTTPContent() ?: "";

		// A multipart upload's body arrives as a **byte array** on Adobe
		// ColdFusion, and `trim()` on one throws — so before this guard every
		// `multipart/form-data` request to the API died at the boundary,
		// whatever endpoint it was aimed at. Nothing below wants the bytes
		// either: ColdFusion has already unpacked the parts into FORM, and the
		// file itself is read by `fileUpload()`.
		if ( !isSimpleValue( raw ) ) {
			return true;
		}

		var body = trim( raw );

		if ( !len( body ) ) {
			return true;
		}

		var rawType     = arguments.event.getHTTPHeader( "Content-Type", "" );
		var contentType = isNull( rawType ) ? "" : lCase( rawType );

		if ( find( "json", contentType ) ) {
			if ( !isJSON( body ) ) {
				return false;
			}

			var parsed = deserializeJSON( body );

			// A bare array or string is not something `rc` can absorb, and
			// quietly ignoring it would hide a client's mistake.
			if ( !isStruct( parsed ) ) {
				return false;
			}

			for ( var key in parsed ) {
				if ( !structKeyExists( arguments.rc, key ) ) {
					arguments.rc[ key ] = parsed[ key ];
				}
			}

			return true;
		}

		// Form-encoded on a verb ColdFusion does not unpack for us.
		if ( find( "application/x-www-form-urlencoded", contentType ) ) {
			for ( var pair in listToArray( body, "&" ) ) {
				var name = urlDecode( listFirst( pair, "=" ) );

				if ( len( name ) && !structKeyExists( arguments.rc, name ) ) {
					arguments.rc[ name ] = find( "=", pair )
						? urlDecode( listRest( pair, "=" ) )
						: "";
				}
			}
		}

		return true;
	}

	private string function bearerToken( event ){
		// `event.getHTTPHeader()` rather than `getHTTPRequestData()`. The
		// latter reads the *real* HTTP request, which is right in production
		// and useless anywhere the framework is driving the request itself — a
		// simulated request in a spec has no such header, so every
		// authenticated test would have failed with a 401 while the code was
		// perfectly correct. Reading through the event works in both.
		var header = arguments.event.getHTTPHeader( "Authorization", "" );

		// Explicitly, because on Adobe ColdFusion an absent header can come
		// back as null despite the default — ColdBox's own source carries a
		// comment about exactly that. Without this, every *unauthenticated*
		// request died with "variable HEADER is undefined" instead of
		// answering 401.
		if ( isNull( header ) ) {
			return "";
		}

		if ( !reFindNoCase( "^Bearer\s+", header ) ) {
			return "";
		}

		return trim( reReplaceNoCase( header, "^Bearer\s+", "" ) );
	}

	private string function requiredPermission( required string action ){
		if ( structKeyExists( variables.permissions, arguments.action ) ) {
			return variables.permissions[ arguments.action ];
		}

		return variables.permissions[ "$every" ] ?: "";
	}

}
