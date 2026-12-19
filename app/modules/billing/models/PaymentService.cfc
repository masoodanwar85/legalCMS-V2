/**
 * Payments received into the firm's office account (plan module C04), and
 * how they settle invoices. Trust money is not handled here (group 13).
 *
 * - Recording a payment takes an `Idempotency-Key`: the same request sent
 *   twice records one payment, and the repeat gets the first one back.
 * - A payment is allocated to issued invoices, never for more than it has
 *   left or more than an invoice still owes; both rows are locked while
 *   that is checked, so two allocations at once cannot over-settle either.
 * - A payment entered in error is reversed with a reason, never deleted.
 *   Its allocations stay as a record but stop counting, so the invoices owe
 *   again.
 * - Each of these writes its change-log entry in the same transaction, through
 *   the `audit` closure it is given (see `ApiHandler.auditor()`).
 * - Paying an invoice of a closed matter does not reopen the matter.
 */
component singleton {

	property name="payments"    inject="PaymentRepository@billing";
	property name="allocations" inject="PaymentAllocationRepository@billing";
	property name="invoices"    inject="InvoiceRepository@billing";
	property name="clients"     inject="ClientService@clients";
	property name="walls"       inject="MatterAccessService@matters";
	property name="timeline"    inject="MatterEventRepository@matters";
	property name="reader"      inject="ValueReader@clients";
	property name="money"       inject="Money@billing";
	property name="clock"       inject="Clock@billing";

	variables.ERROR    = "Billing.InvalidPayment";
	variables.STATE    = "Billing.InvalidState";
	variables.METHODS  = [ "eft", "card", "cheque", "cash", "other" ];
	variables.STATUSES = [ "received", "reversed" ];

	numeric function count( required numeric firmId, required struct user, required struct input ){
		return variables.payments.countSearch( arguments.firmId, val( arguments.user.id ), cleanFilters( arguments.input ) );
	}

	/**
	 * @input status, unallocated
	 * A payment allocated to an invoice on a matter behind a wall from the
	 * user is left out: its payer and amounts would tell them about it.
	 */
	array function list(
		required numeric firmId,
		required struct user,
		required struct input,
		numeric limit  = 25,
		numeric offset = 0
	){
		return variables.payments.search(
			arguments.firmId,
			val( arguments.user.id ),
			cleanFilters( arguments.input ),
			arguments.limit,
			arguments.offset
		);
	}

	/**
	 * The payment with its allocations, or {} when any of them is to an
	 * invoice on a matter the user cannot see (so it reads as not found, and
	 * cannot be allocated or reversed by them either).
	 */
	struct function get( required numeric firmId, required struct user, required numeric id ){
		var found = arguments.id > 0 ? variables.payments.findDetailed( arguments.firmId, arguments.id ) : {};

		if ( found.isEmpty() ) {
			return {};
		}

		var shown = variables.allocations.forPayment( arguments.firmId, found.id );

		for ( var allocation in shown ) {
			if ( !variables.walls.canSee( arguments.firmId, arguments.user, allocation.matterId ) ) {
				return {};
			}
		}

		found[ "allocations" ] = shown;
		found.delete( "idempotencyKey" );

		return found;
	}

	/**
	 * @input receivedOn, amount, paymentMethod, and optionally reference,
	 *        payerClientId, payerName, note, allocations [ { invoiceId, amount } ]
	 * @idempotencyKey Required: the same key again returns the first payment.
	 * @return `{ payment, repeated }`
	 */
	struct function create(
		required numeric firmId,
		required struct user,
		required struct input,
		required string idempotencyKey,
		required any audit
	){
		var key = trim( arguments.idempotencyKey );

		if ( !len( key ) ) {
			throw( type = variables.ERROR, message = "Send an Idempotency-Key header, so a repeated request cannot record the payment twice.", extendedInfo = "idempotencyKey" );
		}

		if ( len( key ) > 100 ) {
			throw( type = variables.ERROR, message = "An Idempotency-Key is at most 100 characters.", extendedInfo = "idempotencyKey" );
		}

		var earlier = variables.payments.findByKey( arguments.firmId, key );

		if ( !earlier.isEmpty() ) {
			return { "payment" : get( arguments.firmId, arguments.user, earlier.id ), "repeated" : true };
		}

		var data       = clean( arguments.firmId, arguments.input );
		var requested  = reader.valueOf( arguments.input, "allocations", [] );
		var made       = {};

		if ( !isArray( requested ) ) {
			throw( type = variables.ERROR, message = "Allocations are a list of { invoiceId, amount }.", extendedInfo = "allocations" );
		}

		data[ "idempotencyKey" ]  = key;
		data[ "status" ]          = "received";
		data[ "createdByUserId" ] = val( arguments.user.id );
		data[ "createdByName" ]   = arguments.user.name;

		try {
			transaction {
				made = variables.payments.insert( arguments.firmId, data );

				for ( var item in requested ) {
					if ( !isStruct( item ) ) {
						throw( type = variables.ERROR, message = "Allocations are a list of { invoiceId, amount }.", extendedInfo = "allocations" );
					}

					allocateLocked( arguments.firmId, arguments.user, made.id, item );
				}

				made = get( arguments.firmId, arguments.user, made.id );
				arguments.audit( "create", "payment", made.id, {}, made );
			}
		} catch ( any e ) {
			// The same key sent twice at once: the second insert lost to the first.
			if ( ( e.type ?: "" ) == "Records.AlreadyExists" ) {
				var winner = variables.payments.findByKey( arguments.firmId, key );

				if ( !winner.isEmpty() ) {
					return { "payment" : get( arguments.firmId, arguments.user, winner.id ), "repeated" : true };
				}
			}

			rethrow;
		}

		return { "payment" : made, "repeated" : false };
	}

	/** @input invoiceId, amount */
	struct function allocate( required numeric firmId, required struct user, required numeric id, required struct input, required any audit ){
		if ( variables.payments.findInFirm( arguments.firmId, arguments.id ).isEmpty() ) {
			throw( type = "Billing.NotFound", message = "No such payment." );
		}

		var after = {};

		transaction {
			variables.payments.lockRow( arguments.firmId, arguments.id );

			var before = get( arguments.firmId, arguments.user, arguments.id );

			allocateLocked( arguments.firmId, arguments.user, arguments.id, arguments.input );

			after = get( arguments.firmId, arguments.user, arguments.id );
			arguments.audit( "update", "payment", arguments.id, before, after );
		}

		return after;
	}

	/** @input reason */
	struct function reversePayment(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input,
		required any audit
	){
		var current = variables.payments.findInFirm( arguments.firmId, arguments.id );

		if ( current.isEmpty() ) {
			throw( type = "Billing.NotFound", message = "No such payment." );
		}

		if ( current.status != "received" ) {
			throw( type = variables.STATE, message = "This payment has already been reversed." );
		}

		// The trust ledger holds the other half: reversing only this would
		// leave the money out of trust with nothing to show it paid the bill.
		if ( current.paymentMethod == "trust" ) {
			throw( type = variables.STATE, message = "This payment was made from trust. Reverse the trust payment instead." );
		}

		var reason = reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 500, variables.ERROR, true );
		var after  = {};

		transaction {
			variables.payments.lockRow( arguments.firmId, current.id );

			var before = get( arguments.firmId, arguments.user, current.id );

			variables.payments.updateInFirm( arguments.firmId, current.id, arguments.version, {
				"status"           : "reversed",
				"reversedAt"       : now(),
				"reversalReason"   : reason,
				"reversedByUserId" : val( arguments.user.id ),
				"reversedByName"   : arguments.user.name
			} );

			for ( var allocation in variables.allocations.forPayment( arguments.firmId, current.id ) ) {
				note( arguments.firmId, arguments.user, allocation.matterId, "Payment of $#allocation.amount# against invoice #allocation.invoiceNumber# reversed: #reason#" );
			}

			after = get( arguments.firmId, arguments.user, current.id );
			arguments.audit( "update", "payment", current.id, before, after );
		}

		return after;
	}

	/* ----------------------------------------------------------- from trust */

	/**
	 * The office side of a withdrawal from trust for legal costs: a payment
	 * of method `trust`, allocated to the invoice. Only the trust module
	 * records these; `create` refuses the method.
	 *
	 * Call inside the trust posting's `transaction`, so both sides are saved
	 * or neither is. Locks the payment, then the invoice, as every
	 * allocation does.
	 *
	 * @throws Billing.InvalidPayment (field invoiceId or amount) when the
	 *         invoice is not an issued one the user can see, or owes less.
	 */
	struct function recordFromTrust(
		required numeric firmId,
		required struct user,
		required numeric invoiceId,
		required string amount,
		required string receivedOn,
		required string reference,
		required string payerName
	){
		var made = variables.payments.insert( arguments.firmId, {
			"receivedOn"      : arguments.receivedOn,
			"amount"          : arguments.amount,
			"paymentMethod"   : "trust",
			"reference"       : left( arguments.reference, 255 ),
			"payerClientId"   : 0,
			"payerName"       : left( arguments.payerName, 255 ),
			"note"            : "Withdrawn from trust for legal costs.",
			"idempotencyKey"  : "trust-" & lCase( createUUID() ),
			"status"          : "received",
			"createdByUserId" : val( arguments.user.id ),
			"createdByName"   : arguments.user.name
		} );

		allocateLocked( arguments.firmId, arguments.user, made.id, { "invoiceId" : arguments.invoiceId, "amount" : arguments.amount } );

		return made;
	}

	/**
	 * Reverse the office payment a trust withdrawal made, when that
	 * withdrawal is itself reversed. Call inside the trust reversal's
	 * `transaction`.
	 *
	 * @return `{ before, after }` for the change log, or {} when there was nothing to reverse.
	 */
	struct function reverseFromTrust( required numeric firmId, required struct user, required numeric id, required string reason ){
		var current = variables.payments.findInFirm( arguments.firmId, arguments.id );

		if ( current.isEmpty() || current.status != "received" ) {
			return {};
		}

		var updated = variables.payments.updateInFirm( arguments.firmId, current.id, current.version, {
			"status"           : "reversed",
			"reversedAt"       : now(),
			"reversalReason"   : left( arguments.reason, 500 ),
			"reversedByUserId" : val( arguments.user.id ),
			"reversedByName"   : arguments.user.name
		} );

		for ( var allocation in variables.allocations.forPayment( arguments.firmId, current.id ) ) {
			note( arguments.firmId, arguments.user, allocation.matterId, "Payment from trust of $#allocation.amount# against invoice #allocation.invoiceNumber# reversed: #arguments.reason#" );
		}

		return { "before" : current, "after" : updated };
	}

	/* ----------------------------------------------------------- internals */

	/** Check and record one allocation. Call inside a `transaction`. */
	private function allocateLocked( required numeric firmId, required struct user, required numeric paymentId, required struct input ){
		var invoiceId = reader.readId( reader.valueOf( arguments.input, "invoiceId" ), "invoiceId", variables.ERROR );
		var amount    = variables.money.read( reader.valueOf( arguments.input, "amount" ), "amount", variables.ERROR );

		// Payment first, then invoice: every path locks in this order, so two
		// allocations cannot deadlock each other.
		variables.payments.lockRow( arguments.firmId, arguments.paymentId );

		var payment = variables.payments.findDetailed( arguments.firmId, arguments.paymentId );

		if ( payment.status != "received" ) {
			throw( type = variables.STATE, message = "A reversed payment cannot be allocated." );
		}

		if ( invoiceId == 0 || !variables.invoices.lockRow( arguments.firmId, invoiceId ) ) {
			throw( type = variables.ERROR, message = "Choose an issued invoice.", extendedInfo = "invoiceId" );
		}

		var invoice = variables.invoices.findDetailed( arguments.firmId, invoiceId );

		if ( !variables.walls.canSee( arguments.firmId, arguments.user, invoice.matterId ) || invoice.status != "issued" ) {
			throw( type = variables.ERROR, message = "Choose an issued invoice.", extendedInfo = "invoiceId" );
		}

		if ( variables.money.compareAmounts( amount, payment.unallocated ) > 0 ) {
			throw( type = variables.ERROR, message = "Only $#payment.unallocated# of this payment is left to allocate.", extendedInfo = "amount" );
		}

		if ( variables.money.compareAmounts( amount, invoice.outstanding ) > 0 ) {
			throw( type = variables.ERROR, message = "Invoice #invoice.invoiceNumber# only has $#invoice.outstanding# owing.", extendedInfo = "amount" );
		}

		try {
			variables.allocations.insert( arguments.firmId, { "paymentId" : arguments.paymentId, "invoiceId" : invoiceId, "amount" : amount } );
		} catch ( any e ) {
			if ( ( e.type ?: "" ) == "Records.AlreadyExists" ) {
				throw( type = "Billing.AllocationExists", message = "This payment is already allocated to invoice #invoice.invoiceNumber#." );
			}

			rethrow;
		}

		note( arguments.firmId, arguments.user, invoice.matterId, "Payment of $#amount# received against invoice #invoice.invoiceNumber#" );
	}

	private struct function clean( required numeric firmId, required struct input ){
		var receivedOn = reader.readDate( reader.valueOf( arguments.input, "receivedOn" ), "receivedOn", variables.ERROR, true );

		if ( compare( receivedOn, variables.clock.today() ) > 0 ) {
			throw( type = variables.ERROR, message = "A payment cannot be received on a day that has not happened.", extendedInfo = "receivedOn" );
		}

		var payerId   = reader.readId( reader.valueOf( arguments.input, "payerClientId" ), "payerClientId", variables.ERROR );
		var payerName = reader.readText( reader.valueOf( arguments.input, "payerName" ), "payerName", 255, variables.ERROR );

		if ( payerId > 0 ) {
			var payer = variables.clients.get( arguments.firmId, payerId );

			if ( payer.isEmpty() ) {
				throw( type = variables.ERROR, message = "Choose a client of this firm.", extendedInfo = "payerClientId" );
			}

			if ( !len( payerName ) ) {
				payerName = payer.contact.displayName;
			}
		}

		return {
			"receivedOn"    : receivedOn,
			"amount"        : variables.money.read( reader.valueOf( arguments.input, "amount" ), "amount", variables.ERROR ),
			"paymentMethod" : reader.readChoice( reader.valueOf( arguments.input, "paymentMethod" ), variables.METHODS, "paymentMethod", variables.ERROR ),
			"reference"     : reader.readText( reader.valueOf( arguments.input, "reference" ), "reference", 255, variables.ERROR ),
			"payerClientId" : payerId,
			"payerName"     : payerName,
			"note"          : reader.readText( reader.valueOf( arguments.input, "note" ), "note", 1000, variables.ERROR )
		};
	}

	private struct function cleanFilters( required struct input ){
		var filters     = {};
		var status      = reader.valueOf( arguments.input, "status" );
		var unallocated = reader.valueOf( arguments.input, "unallocated" );

		if ( len( status ) ) {
			filters[ "status" ] = reader.readChoice( status, variables.STATUSES, "status", variables.ERROR );
		}

		if ( isBoolean( unallocated ) && unallocated ) {
			filters[ "unallocated" ] = true;
		}

		return filters;
	}

	private function note( required numeric firmId, required struct user, required numeric matterId, required string summary ){
		variables.timeline.add(
			arguments.firmId,
			arguments.matterId,
			"billing",
			left( arguments.summary, 255 ),
			"",
			val( arguments.user.id ),
			arguments.user.name
		);
	}

}
