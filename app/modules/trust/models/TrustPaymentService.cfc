/**
 * Payments of trust money, prepared by one person and authorised by another
 * (plan module C05).
 *
 * Preparing a payment checks it as a posting would be checked, but posts
 * nothing: no number, no entries, no change to a balance. Someone else with
 * trust.withdraw then authorises it, which checks everything again and posts
 * it (see TrustPostingService), or rejects it with a reason. The preparer may
 * reject their own, to withdraw it, but never authorise it.
 *
 * The two-person rule is this system's control, not the rules': r 43(2) lets
 * one authorised principal direct a payment alone. So a firm with one such
 * person can turn it off (soleAuthoriser): they still prepare a payment and
 * then authorise it, and the record names them as both.
 */
component singleton {

	property name="requests"       inject="TrustPaymentRepository@trust";
	property name="transactions"   inject="TrustTransactionRepository@trust";
	property name="postingService" inject="TrustPostingService@trust";
	property name="accountService" inject="TrustAccountService@trust";
	property name="workingDays"    inject="WorkingDays@trust";
	property name="firms"          inject="FirmService@core";
	property name="walls"          inject="MatterAccessService@matters";
	property name="reader"         inject="ValueReader@clients";

	variables.ERROR    = "Trust.InvalidInput";
	variables.STATE    = "Trust.InvalidState";
	variables.SOLE     = "trust.sole_authoriser";
	variables.STATUSES = [ "pending", "authorised", "rejected" ];

	/** @return `{ soleAuthoriser }` */
	struct function getSettings( required numeric firmId ){
		return { "soleAuthoriser" : variables.firms.getSetting( arguments.firmId, variables.SOLE ) == "true" };
	}

	/** @input soleAuthoriser (true or false) */
	struct function saveSettings( required numeric firmId, required struct input ){
		var given = reader.valueOf( arguments.input, "soleAuthoriser" );

		if ( !isSimpleValue( given ) || !isBoolean( given ) ) {
			throw( type = variables.ERROR, message = "Must be true or false.", extendedInfo = "soleAuthoriser" );
		}

		variables.firms.setSetting( arguments.firmId, variables.SOLE, given ? "true" : "false" );

		return getSettings( arguments.firmId );
	}

	numeric function count( required numeric firmId, required struct user, required struct input ){
		return variables.requests.countSearch( arguments.firmId, val( arguments.user.id ), cleanFilters( arguments.firmId, arguments.user, arguments.input ) );
	}

	/** @input status, ledgerId */
	array function list( required numeric firmId, required struct user, required struct input, numeric limit = 25, numeric offset = 0 ){
		var found = variables.requests.search(
			arguments.firmId,
			val( arguments.user.id ),
			cleanFilters( arguments.firmId, arguments.user, arguments.input ),
			arguments.limit,
			arguments.offset
		);
		var daysOff = variables.workingDays.daysOff( arguments.firmId );

		for ( var waiting in found ) {
			waiting[ "recordBy" ] = variables.workingDays.recordBy( waiting.paidOn, daysOff );
		}

		return found;
	}

	/** {} when missing or on a ledger behind a wall. */
	struct function get( required numeric firmId, required struct user, required numeric id ){
		var found = arguments.id > 0 ? variables.requests.findDetailed( arguments.firmId, arguments.id ) : {};

		if ( found.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, found.matterId ) ) {
			return {};
		}

		found[ "recordBy" ] = variables.workingDays.recordBy( found.paidOn, variables.workingDays.daysOff( arguments.firmId ) );

		return found;
	}

	/**
	 * @input  As TrustPostingService.checkPayment().
	 * @return `{ request, repeated }`
	 */
	struct function prepare( required numeric firmId, required struct user, required struct input, required string idempotencyKey ){
		var key     = variables.postingService.readKey( arguments.idempotencyKey );
		var earlier = repeatOf( arguments.firmId, arguments.user, key );

		if ( !earlier.isEmpty() ) {
			return earlier;
		}

		var data = variables.postingService.checkPayment( arguments.firmId, arguments.user, arguments.input ).data;
		var made = {};

		try {
			made = variables.requests.insert( arguments.firmId, {
				"ledgerId"         : reader.readId( reader.valueOf( arguments.input, "ledgerId" ), "ledgerId", variables.ERROR ),
				"authorityId"      : data.authorityId,
				"invoiceId"        : data.invoiceId,
				"amount"           : data.amount,
				"paidOn"           : data.transactionDate,
				"paymentForm"      : data.paymentForm,
				"payeeName"        : data.counterpartyName,
				"reference"        : data.counterpartyReference,
				"purpose"          : data.purpose,
				"status"           : "pending",
				"idempotencyKey"   : key,
				"preparedByUserId" : val( arguments.user.id ),
				"preparedByName"   : arguments.user.name
			} );
		} catch ( "Records.AlreadyExists" e ) {
			// The same key sent twice at once: this insert lost to the first.
			return repeatOf( arguments.firmId, arguments.user, key );
		}

		return { "request" : get( arguments.firmId, arguments.user, made.id ), "repeated" : false };
	}

	/**
	 * Post a payment someone else prepared. Asked again by the same person
	 * once posted, it answers with the posting it made.
	 *
	 * @audit  As TrustPostingService's postings.
	 * @return As TrustPostingService's postings.
	 */
	struct function authorise(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required any audit
	){
		var current = requireRequest( arguments.firmId, arguments.user, arguments.id );

		if ( current.status == "authorised" && val( current.decidedByUserId ) == val( arguments.user.id ) ) {
			return {
				"transaction"    : variables.postingService.get( arguments.firmId, arguments.user, val( current.transactionId ) ),
				"repeated"       : true,
				"ledgersInDebit" : []
			};
		}

		refuseDecided( current );

		if ( val( current.preparedByUserId ) == val( arguments.user.id ) && !getSettings( arguments.firmId ).soleAuthoriser ) {
			throw( type = variables.STATE, message = "Someone other than the person who prepared it authorises a payment." );
		}

		return variables.postingService.payment( arguments.firmId, arguments.user, current.id, arguments.version, arguments.audit );
	}

	/** @input reason */
	struct function reject( required numeric firmId, required struct user, required numeric id, required numeric version, required struct input ){
		var current = requireRequest( arguments.firmId, arguments.user, arguments.id );

		refuseDecided( current );

		variables.requests.updateInFirm( arguments.firmId, current.id, arguments.version, {
			"status"          : "rejected",
			"decidedAt"       : now(),
			"decidedByUserId" : val( arguments.user.id ),
			"decidedByName"   : arguments.user.name,
			"rejectedReason"  : reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 500, variables.ERROR, true )
		} );

		return get( arguments.firmId, arguments.user, current.id );
	}

	/* ----------------------------------------------------------- internals */

	private struct function requireRequest( required numeric firmId, required struct user, required numeric id ){
		var found = get( arguments.firmId, arguments.user, arguments.id );

		if ( found.isEmpty() ) {
			throw( type = "Trust.NotFound", message = "No such trust payment." );
		}

		return found;
	}

	private function refuseDecided( required struct current ){
		if ( arguments.current.status != "pending" ) {
			throw( type = variables.STATE, message = "This payment has already been #arguments.current.status#." );
		}
	}

	/** The request this key already made, or {}. Used by someone else, or for another posting, it is refused. */
	private struct function repeatOf( required numeric firmId, required struct user, required string key ){
		var found = variables.requests.findByKey( arguments.firmId, arguments.key );

		if ( found.isEmpty() && variables.transactions.findByKey( arguments.firmId, arguments.key ).isEmpty() ) {
			return {};
		}

		if ( found.isEmpty() || val( found.preparedByUserId ) != val( arguments.user.id ) ) {
			throw( type = "Trust.KeyInUse", message = "This Idempotency-Key was already used for a different posting. Send a new key." );
		}

		return { "request" : requireRequest( arguments.firmId, arguments.user, found.id ), "repeated" : true };
	}

	private struct function cleanFilters( required numeric firmId, required struct user, required struct input ){
		var filters  = {};
		var status   = reader.valueOf( arguments.input, "status" );
		var ledgerId = reader.readId( reader.valueOf( arguments.input, "ledgerId" ), "ledgerId", variables.ERROR );

		if ( len( status ) ) {
			filters[ "status" ] = reader.readChoice( status, variables.STATUSES, "status", variables.ERROR );
		}

		if ( ledgerId > 0 ) {
			if ( variables.accountService.visibleLedger( arguments.firmId, arguments.user, ledgerId ).isEmpty() ) {
				throw( type = "Trust.NotFound", message = "No such ledger." );
			}

			filters[ "ledgerId" ] = ledgerId;
		}

		return filters;
	}

}
