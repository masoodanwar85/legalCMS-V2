/**
 * What every trust handler shares: who is asking, the id in the route,
 * and the request's Idempotency-Key. Kept out of `handlers/` so it is never
 * routed to itself.
 */
component extends="core.models.api.ApiHandler" {

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

	/** The route's id, or 0 when it is not a whole number. */
	private numeric function routeId( rc ){
		return structKeyExists( rc, "id" ) && reFind( "^[0-9]{1,18}$", rc.id ) ? val( rc.id ) : 0;
	}

	private string function idempotencyKey( event ){
		return trim( event.getHTTPHeader( "Idempotency-Key", "" ) );
	}

	/**
	 * Run a change to an existing record: 404 when it is not there, 409
	 * when the caller's version is stale (and, with `versionRequired`, 422
	 * when they sent none), then the change, the change log and the response.
	 *
	 * @before   The record as the caller may see it; {} answers 404.
	 * @work     A closure taking no arguments, returning the record after.
	 */
	private function change(
		event,
		rc,
		prc,
		required string resourceType,
		required string missingMessage,
		required struct before,
		required any work,
		boolean versionRequired = false,
		numeric statusCode      = 200
	){
		if ( arguments.before.isEmpty() ) {
			return fail( arguments.event, 404, "not_found", arguments.missingMessage );
		}

		if ( arguments.versionRequired && refuseMissing( arguments.event, arguments.rc, [ "version" ] ) ) {
			return;
		}

		if ( structKeyExists( arguments.before, "version" ) && refuseIfStale( arguments.event, arguments.rc, arguments.before.version ) ) {
			return;
		}

		var after = {};

		try {
			after = arguments.work();
		} catch ( any e ) {
			return failFromException( arguments.event, e );
		}

		recordChange( arguments.prc, "update", arguments.resourceType, arguments.before.id, arguments.before, after );

		return respond( event = arguments.event, data = after, statusCode = arguments.statusCode );
	}

	/** Run a create: the service call, the change log, 201. */
	private function created( event, prc, required string resourceType, required any work ){
		var made = {};

		try {
			made = arguments.work();
		} catch ( any e ) {
			return failFromException( arguments.event, e );
		}

		recordChange( arguments.prc, "create", arguments.resourceType, made.id, {}, made );

		return respond( event = arguments.event, data = made, statusCode = 201 );
	}

	/** Run a read that a service may refuse (a bad filter, a hidden matter). */
	private function read( event, required any work ){
		var found = "";

		try {
			found = arguments.work();
		} catch ( any e ) {
			return failFromException( arguments.event, e );
		}

		return respond( event = arguments.event, data = found );
	}

	/**
	 * Run a posting: the service call, then 201 with the transaction, or 200
	 * with the first one when the Idempotency-Key was seen before. The
	 * transaction carries `ledgersInDebit`, the ledgers it left below nothing.
	 */
	private function posted( event, prc, required any work ){
		var outcome = {};

		try {
			outcome = arguments.work();
		} catch ( any e ) {
			return failFromException( arguments.event, e );
		}

		var data = duplicate( outcome.transaction );

		data[ "ledgersInDebit" ] = outcome.ledgersInDebit;

		if ( outcome.repeated ) {
			return respond( event = arguments.event, data = data );
		}

		recordChange( arguments.prc, "create", "trust_transaction", data.id, {}, data );

		// What the posting changed besides: the original it reversed, an office payment it made or reversed.
		for ( var changed in outcome.changes ) {
			recordChange( arguments.prc, changed.action, changed.resourceType, changed.id, changed.before, changed.after );
		}

		return respond( event = arguments.event, data = data, statusCode = 201 );
	}

}
