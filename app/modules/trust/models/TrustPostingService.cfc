/**
 * Receipts, payments and transfers of trust money (plan module C05), and the
 * reversal of one entered in error.
 *
 * Every posting runs the same way, in one database transaction:
 *
 *   1. lock the trust account's row, so postings to one account happen one at
 *      a time: two withdrawals at once cannot both see the same balance;
 *   2. check the ledgers are open and, for money going out, that the ledger
 *      holds enough (a ledger is never overdrawn by a payment or transfer;
 *      Uniform Law s 148 deals with deficiencies, and we refuse to make one);
 *   3. take the next number for the account and kind (no gaps: receipts are
 *      consecutive, r 36(5); journal entries consecutive, r 46(4));
 *   4. write the transaction and its entries, then the matter's timeline;
 *   5. write the change log, through the `audit` closure each posting is given
 *      (see `ApiHandler.auditor()`): if that fails, nothing is posted.
 *
 * Every posting takes an Idempotency-Key: the same request sent twice posts
 * once, and the repeat gets the first one back.
 *
 * Money goes out only by cheque or EFT (Uniform Law s 144(1)), against a
 * written authority recorded first (see TrustAuthorityService). A payment is
 * prepared by one person and posted when another authorises it (see
 * TrustPaymentService); a transfer or a reversal is authorised by the person
 * posting it. The trust.withdraw permission should be held only by those the
 * practice names as authorised (r 43(2)). A withdrawal for legal costs can settle an issued
 * invoice: the office payment is recorded in the same transaction.
 *
 * Each transaction shows the day it should have been recorded by, 5 working
 * days after its date (rr 44, 45 and 47), and whether it was recorded later.
 * A late entry is never refused: the record has to show what happened. For a
 * receipt the rules count from the day the receipt was made out; we count
 * from the day the money was received, which is never later.
 *
 * Nothing is edited or deleted. A mistake is reversed by a new, numbered
 * transaction with the opposite entries (r 40(2)(e)); the original is marked
 * reversed. Reversing a receipt (a dishonoured cheque) can leave a ledger in
 * debit: that is recorded, not refused, because it is what happened, and the
 * response says so. Uniform Law s 154 requires a deficiency to be reported;
 * this system does not report it for you.
 */
component singleton {

	property name="accounts"     inject="TrustAccountRepository@trust";
	property name="ledgers"      inject="TrustLedgerRepository@trust";
	property name="transactions" inject="TrustTransactionRepository@trust";
	property name="entries"      inject="TrustEntryRepository@trust";
	property name="authorities"  inject="TrustAuthorityRepository@trust";
	property name="reconciliations" inject="TrustReconciliationRepository@trust";
	property name="accountService" inject="TrustAccountService@trust";
	property name="invoices"     inject="InvoiceRepository@billing";
	property name="payments"     inject="PaymentService@billing";
	property name="walls"        inject="MatterAccessService@matters";
	property name="timeline"     inject="MatterEventRepository@matters";
	property name="reader"       inject="ValueReader@clients";
	property name="money"        inject="Money@billing";
	property name="clock"        inject="Clock@billing";
	property name="paymentRequests" inject="TrustPaymentRepository@trust";
	property name="workingDays"  inject="WorkingDays@trust";

	variables.ERROR         = "Trust.InvalidInput";
	variables.STATE         = "Trust.InvalidState";
	variables.RECEIPT_FORMS = [ "cash", "cheque", "eft", "direct_deposit", "other" ];
	variables.PAYMENT_FORMS = [ "cheque", "eft" ];
	variables.KINDS         = [ "receipt", "payment", "transfer" ];
	variables.COSTS_BASES   = [ "costs_bill", "costs_instruction" ];

	/* ----------------------------------------------------------- reads */

	numeric function count( required numeric firmId, required struct user, required struct input ){
		return variables.transactions.countSearch( arguments.firmId, val( arguments.user.id ), cleanFilters( arguments.firmId, arguments.user, arguments.input ) );
	}

	/** @input trustAccountId, ledgerId, kind, from, to */
	array function list( required numeric firmId, required struct user, required struct input, numeric limit = 25, numeric offset = 0 ){
		var daysOff = variables.workingDays.daysOff( arguments.firmId );
		var found   = [];

		for ( var record in variables.transactions.search(
			arguments.firmId,
			val( arguments.user.id ),
			cleanFilters( arguments.firmId, arguments.user, arguments.input ),
			arguments.limit,
			arguments.offset
		) ) {
			found.append( withDeadline( record, daysOff ) );
		}

		return found;
	}

	/** The transaction with its entries; {} when missing or touching a matter behind a wall. */
	struct function get( required numeric firmId, required struct user, required numeric id ){
		var found = arguments.id > 0 ? variables.transactions.findDetailed( arguments.firmId, arguments.id ) : {};

		if ( found.isEmpty() ) {
			return {};
		}

		for ( var entry in found.entries ) {
			if ( !variables.walls.canSee( arguments.firmId, arguments.user, entry.matterId ) ) {
				return {};
			}
		}

		found.delete( "idempotencyKey" );

		return withDeadline( found, variables.workingDays.daysOff( arguments.firmId ) );
	}

	/* ----------------------------------------------------------- receipt */

	/**
	 * Trust money received for one ledger.
	 *
	 * @input ledgerId, amount, receivedOn, paymentForm (cash, cheque, eft,
	 *        direct_deposit, other), payerName, purpose, and optionally
	 *        reference, drawerName, drawerBank, drawerBranch (a cheque's
	 *        drawer and bank, for the deposit record, r 37(2)), depositedOn
	 * @return `{ transaction, repeated }`
	 */
	struct function receipt(
		required numeric firmId,
		required struct user,
		required struct input,
		required string idempotencyKey,
		required any audit
	){
		var key     = readKey( arguments.idempotencyKey );
		var earlier = repeatOf( arguments.firmId, arguments.user, key, "receipt" );

		if ( !earlier.isEmpty() ) {
			return earlier;
		}

		var ledger     = requireLedger( arguments.firmId, arguments.user, arguments.input, "ledgerId" );
		var amount     = variables.money.read( reader.valueOf( arguments.input, "amount" ), "amount", variables.ERROR );
		var receivedOn = readPastDate( arguments.input, "receivedOn" );
		var receiptForm = reader.readChoice( reader.valueOf( arguments.input, "paymentForm" ), variables.RECEIPT_FORMS, "paymentForm", variables.ERROR );
		var deposited  = reader.readDate( reader.valueOf( arguments.input, "depositedOn" ), "depositedOn", variables.ERROR );

		if ( len( deposited ) && compare( deposited, receivedOn ) < 0 ) {
			throw( type = variables.ERROR, message = "Money cannot be deposited before it was received.", extendedInfo = "depositedOn" );
		}

		if ( len( deposited ) && compare( deposited, variables.clock.today() ) > 0 ) {
			throw( type = variables.ERROR, message = "This date has not happened yet.", extendedInfo = "depositedOn" );
		}

		var data = {
			"kind"                  : "receipt",
			"transactionDate"       : receivedOn,
			"amount"                : amount,
			"paymentForm"           : receiptForm,
			"counterpartyName"      : reader.readText( reader.valueOf( arguments.input, "payerName" ), "payerName", 255, variables.ERROR, true ),
			"counterpartyReference" : reader.readText( reader.valueOf( arguments.input, "reference" ), "reference", 100, variables.ERROR ),
			"drawerName"            : reader.readText( reader.valueOf( arguments.input, "drawerName" ), "drawerName", 255, variables.ERROR ),
			"drawerBank"            : reader.readText( reader.valueOf( arguments.input, "drawerBank" ), "drawerBank", 150, variables.ERROR ),
			"drawerBranch"          : reader.readText( reader.valueOf( arguments.input, "drawerBranch" ), "drawerBranch", 150, variables.ERROR ),
			"depositedOn"           : deposited,
			"purpose"               : reader.readText( reader.valueOf( arguments.input, "purpose" ), "purpose", 500, variables.ERROR, true )
		};

		if ( receiptForm == "cheque" && !len( data.drawerName ) ) {
			throw( type = variables.ERROR, message = "For a cheque, record its drawer.", extendedInfo = "drawerName" );
		}

		return post( arguments.firmId, arguments.user, ledger.trustAccountId, data, [ { "ledger" : ledger, "amount" : amount } ], key, false, arguments.audit );
	}

	/* ----------------------------------------------------------- payment */

	/**
	 * Check a payment out of one ledger, by cheque or EFT, against a written
	 * authority on that ledger. Posts nothing. Checked when it is prepared,
	 * and again when it is authorised; what must not race is checked a third
	 * time under the account's lock, in post().
	 *
	 * @input ledgerId, amount, paidOn, paymentForm (cheque, eft), payeeName,
	 *        reference (the cheque number or EFT reference), purpose,
	 *        authorityId, and optionally invoiceId (an issued invoice of the
	 *        same matter that this payment of legal costs settles)
	 * @return `{ ledger, data }`, the data as a transaction's
	 */
	struct function checkPayment( required numeric firmId, required struct user, required struct input ){
		var ledger    = requireLedger( arguments.firmId, arguments.user, arguments.input, "ledgerId" );
		var amount    = variables.money.read( reader.valueOf( arguments.input, "amount" ), "amount", variables.ERROR );
		var paidOn    = readPastDate( arguments.input, "paidOn" );
		var payee     = reader.readText( reader.valueOf( arguments.input, "payeeName" ), "payeeName", 255, variables.ERROR, true );
		var authority = requireAuthority( arguments.firmId, arguments.input, ledger, paidOn, payee );
		var invoiceId = reader.readId( reader.valueOf( arguments.input, "invoiceId" ), "invoiceId", variables.ERROR );

		if ( invoiceId > 0 ) {
			var invoice = variables.invoices.findInFirm( arguments.firmId, invoiceId );

			if ( invoice.isEmpty() || invoice.matterId != ledger.matterId || invoice.status != "issued" ) {
				throw( type = variables.ERROR, message = "Choose an issued invoice of this ledger's matter.", extendedInfo = "invoiceId" );
			}

			if ( compare( paidOn, invoice.issuedOn ) < 0 ) {
				throw( type = variables.ERROR, message = "Legal costs are withdrawn after the bill is given, on #invoice.issuedOn#.", extendedInfo = "paidOn" );
			}

			if ( authority.basis == "costs_bill" && val( authority.invoiceId ) != invoiceId ) {
				throw( type = variables.ERROR, message = "This authority is for another bill.", extendedInfo = "invoiceId" );
			}

			if ( !variables.COSTS_BASES.find( authority.basis ) ) {
				throw( type = variables.ERROR, message = "Paying an invoice from trust needs an authority to withdraw for legal costs.", extendedInfo = "authorityId" );
			}
		}

		if ( authority.basis == "costs_bill" && invoiceId == 0 ) {
			throw( type = variables.ERROR, message = "This authority rests on a bill. Choose that invoice.", extendedInfo = "invoiceId" );
		}

		var data = {
			"kind"                  : "payment",
			"transactionDate"       : paidOn,
			"amount"                : amount,
			"paymentForm"           : reader.readChoice( reader.valueOf( arguments.input, "paymentForm" ), variables.PAYMENT_FORMS, "paymentForm", variables.ERROR ),
			"counterpartyName"      : payee,
			"counterpartyReference" : reader.readText( reader.valueOf( arguments.input, "reference" ), "reference", 100, variables.ERROR, true ),
			"purpose"               : reader.readText( reader.valueOf( arguments.input, "purpose" ), "purpose", 500, variables.ERROR, true ),
			"authorityId"           : authority.id,
			"invoiceId"             : invoiceId
		};

		refuseReconciled( arguments.firmId, ledger.trustAccountId, paidOn, "paidOn" );
		refuseOverdraw( arguments.firmId, ledger, variables.money.subtract( 0, amount ), paidOn );
		refuseBeyondAuthority( authority, amount );

		return { "ledger" : ledger, "data" : data };
	}

	/**
	 * Post a prepared payment. Only TrustPaymentService calls this, once it has
	 * checked that the user may authorise it.
	 */
	struct function payment(
		required numeric firmId,
		required struct user,
		required numeric requestId,
		required numeric version,
		required any audit
	){
		var waiting = variables.paymentRequests.findInFirm( arguments.firmId, arguments.requestId );
		var checked = checkPayment( arguments.firmId, arguments.user, waiting );

		return post(
			firmId     = arguments.firmId,
			user       = arguments.user,
			accountId  = checked.ledger.trustAccountId,
			data       = checked.data,
			moves      = [ { "ledger" : checked.ledger, "amount" : variables.money.subtract( 0, checked.data.amount ) } ],
			key        = waiting.idempotencyKey,
			guardDebit = true,
			audit      = arguments.audit,
			prepared   = { "request" : waiting, "version" : arguments.version }
		);
	}

	/* ----------------------------------------------------------- transfer */

	/**
	 * Move money from one ledger to another in the same account, by journal
	 * (r 46: only where the practice is entitled to move it, on written
	 * authority, which is the authority on the source ledger).
	 *
	 * @input fromLedgerId, toLedgerId, amount, transferredOn, purpose, authorityId
	 */
	struct function transfer(
		required numeric firmId,
		required struct user,
		required struct input,
		required string idempotencyKey,
		required any audit
	){
		var key     = readKey( arguments.idempotencyKey );
		var earlier = repeatOf( arguments.firmId, arguments.user, key, "transfer" );

		if ( !earlier.isEmpty() ) {
			return earlier;
		}

		var source = requireLedger( arguments.firmId, arguments.user, arguments.input, "fromLedgerId" );
		var target = requireLedger( arguments.firmId, arguments.user, arguments.input, "toLedgerId" );

		if ( source.id == target.id ) {
			throw( type = variables.ERROR, message = "Choose a different ledger to transfer to.", extendedInfo = "toLedgerId" );
		}

		if ( source.trustAccountId != target.trustAccountId ) {
			throw( type = variables.ERROR, message = "Both ledgers must be in the same trust account.", extendedInfo = "toLedgerId" );
		}

		var amount = variables.money.read( reader.valueOf( arguments.input, "amount" ), "amount", variables.ERROR );
		var onDate = readPastDate( arguments.input, "transferredOn" );
		var authority = requireAuthority( arguments.firmId, arguments.input, source, onDate, "" );

		var data = {
			"kind"            : "transfer",
			"transactionDate" : onDate,
			"amount"          : amount,
			"purpose"         : reader.readText( reader.valueOf( arguments.input, "purpose" ), "purpose", 500, variables.ERROR, true ),
			"authorityId"     : authority.id
		};

		return post(
			arguments.firmId,
			arguments.user,
			source.trustAccountId,
			data,
			[
				{ "ledger" : source, "amount" : variables.money.subtract( 0, amount ) },
				{ "ledger" : target, "amount" : amount }
			],
			key,
			true,
			arguments.audit
		);
	}

	/* ----------------------------------------------------------- reverse */

	/**
	 * Reverse a transaction entered in error: a new transaction of the same
	 * kind with the opposite entries, and the original marked reversed.
	 *
	 * @input reason, reversedOn (today)
	 * @return `{ transaction (the reversal), repeated, ledgersInDebit }`
	 */
	struct function reverse(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input,
		required string idempotencyKey,
		required any audit
	){
		var key     = readKey( arguments.idempotencyKey );
		var earlier = repeatOf( arguments.firmId, arguments.user, key, "", arguments.id );

		if ( !earlier.isEmpty() ) {
			return earlier;
		}

		var original = get( arguments.firmId, arguments.user, arguments.id );

		if ( original.isEmpty() ) {
			throw( type = "Trust.NotFound", message = "No such trust transaction." );
		}

		if ( len( original.reversesId ) ) {
			throw( type = variables.STATE, message = "This is itself a reversal. Record the transaction again instead." );
		}

		if ( original.status != "posted" ) {
			throw( type = variables.STATE, message = "This transaction has already been reversed." );
		}

		var reason     = reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 500, variables.ERROR, true );
		var reversedOn = reader.readDate( reader.valueOf( arguments.input, "reversedOn" ), "reversedOn", variables.ERROR );

		if ( !len( reversedOn ) ) {
			reversedOn = variables.clock.today();
		}

		if ( compare( reversedOn, variables.clock.today() ) > 0 ) {
			throw( type = variables.ERROR, message = "This date has not happened yet.", extendedInfo = "reversedOn" );
		}

		if ( compare( reversedOn, original.transactionDate ) < 0 ) {
			throw( type = variables.ERROR, message = "A reversal cannot be dated before the transaction it reverses.", extendedInfo = "reversedOn" );
		}

		var moves = [];

		for ( var entry in original.entries ) {
			moves.append( {
				"ledger" : variables.ledgers.findDetailed( arguments.firmId, entry.ledgerId ),
				"amount" : variables.money.subtract( 0, entry.amount )
			} );
		}

		var data = {
			"kind"                  : original.kind,
			"transactionDate"       : reversedOn,
			"amount"                : original.amount,
			"paymentForm"           : original.paymentForm,
			"counterpartyName"      : original.counterpartyName,
			"counterpartyReference" : original.counterpartyReference,
			"purpose"               : left( "Reversal of #original.kind# #original.transactionNumber#: #reason#", 500 ),
			"authorityId"           : original.authorityId,
			"reversesId"            : original.id
		};

		// A dishonoured receipt is recorded even if it leaves the ledger in debit.
		return post(
			arguments.firmId,
			arguments.user,
			original.trustAccountId,
			data,
			moves,
			key,
			original.kind != "receipt",
			arguments.audit,
			{ "original" : original, "version" : arguments.version, "reason" : reason }
		);
	}

	/* ----------------------------------------------------------- internals */

	/**
	 * Write one posting. See the component comment for the order.
	 *
	 * @moves       [ { ledger, amount (signed) } ]
	 * @guardDebit  Refuse a move that would leave its ledger below nothing.
	 * @reversing   For a reversal: { original, version, reason }.
	 * @prepared    For a payment: { request, version }, marked authorised with the posting.
	 */
	private struct function post(
		required numeric firmId,
		required struct user,
		required numeric accountId,
		required struct data,
		required array moves,
		required string key,
		required boolean guardDebit,
		required any audit,
		struct reversing = {},
		struct prepared  = {}
	){
		var made       = {};
		var posting    = {};
		var inDebit    = [];
		var changes    = [];
		var move       = {};
		var isReversal = !arguments.reversing.isEmpty();
		var invoiceId  = structKeyExists( arguments.data, "invoiceId" ) ? val( arguments.data.invoiceId ) : 0;

		try {
			transaction {
				if ( !variables.accounts.lockRow( arguments.firmId, arguments.accountId ) ) {
					throw( type = variables.ERROR, message = "Choose an open trust account of this firm.", extendedInfo = "trustAccountId" );
				}

				var account = variables.accounts.findInFirm( arguments.firmId, arguments.accountId );

				if ( account.status != "open" && !isReversal ) {
					throw( type = variables.STATE, message = "This trust account is closed." );
				}

				// A reconciled month is closed: a posting dated in it would change figures already agreed to the bank.
				refuseReconciled( arguments.firmId, arguments.accountId, arguments.data.transactionDate, dateField( arguments.data.kind, isReversal ) );

				// Re-read under the lock: a payment authorised twice at once posts once.
				if ( !arguments.prepared.isEmpty()
					&& variables.paymentRequests.findInFirm( arguments.firmId, arguments.prepared.request.id ).status != "pending" ) {
					throw( type = variables.STATE, message = "This payment has already been decided." );
				}

				if ( isReversal ) {
					// Re-read under the lock: two reversals at once cannot both pass.
					var original = variables.transactions.findInFirm( arguments.firmId, arguments.reversing.original.id );

					if ( original.status != "posted" ) {
						throw( type = variables.STATE, message = "This transaction has already been reversed." );
					}
				}

				for ( move in arguments.moves ) {
					var ledger = variables.ledgers.findInFirm( arguments.firmId, move.ledger.id );

					if ( ledger.status != "open" && !isReversal ) {
						throw( type = variables.STATE, message = "Trust ledger #ledger.ledgerNumber# is closed." );
					}

					var after = variables.money.add( variables.ledgers.balanceOf( arguments.firmId, ledger.id ), move.amount );

					if ( arguments.guardDebit && variables.money.compareAmounts( move.amount, 0 ) < 0 ) {
						refuseOverdraw( arguments.firmId, ledger, move.amount, arguments.data.transactionDate );
					}

					if ( variables.money.compareAmounts( after, 0 ) < 0 ) {
						if ( arguments.guardDebit ) {
							throw(
								type         = variables.ERROR,
								message      = "Trust ledger #ledger.ledgerNumber# holds only $#variables.ledgers.balanceOf( arguments.firmId, ledger.id )#. A ledger cannot be overdrawn.",
								extendedInfo = "amount"
							);
						}

						inDebit.append( { "ledgerId" : ledger.id, "ledgerNumber" : ledger.ledgerNumber, "balance" : after } );
					}
				}

				if ( structKeyExists( arguments.data, "authorityId" ) && val( arguments.data.authorityId ) > 0 && !isReversal ) {
					// Re-read under the lock: two payments on one authority cannot both use its last dollar.
					var authority = variables.authorities.findDetailed( arguments.firmId, arguments.data.authorityId );

					if ( authority.isEmpty() || authority.status != "active" || authority.ledgerId != arguments.moves[ 1 ].ledger.id ) {
						throw( type = variables.ERROR, message = "This authority has been revoked.", extendedInfo = "authorityId" );
					}

					refuseBeyondAuthority( authority, arguments.data.amount );
				}

				arguments.data[ "trustAccountId" ]     = arguments.accountId;
				arguments.data[ "transactionNumber" ]  = variables.transactions.nextNumber( arguments.firmId, arguments.accountId, arguments.data.kind );
				arguments.data[ "status" ]             = "posted";
				arguments.data[ "idempotencyKey" ]     = arguments.key;
				arguments.data[ "preparedByUserId" ]   = val( arguments.user.id );
				arguments.data[ "preparedByName" ]     = arguments.user.name;

				if ( !arguments.prepared.isEmpty() ) {
					arguments.data[ "preparedByUserId" ] = val( arguments.prepared.request.preparedByUserId );
					arguments.data[ "preparedByName" ]   = arguments.prepared.request.preparedByName;
				}

				if ( arguments.data.kind != "receipt" ) {
					arguments.data[ "authorisedByUserId" ] = val( arguments.user.id );
					arguments.data[ "authorisedByName" ]   = arguments.user.name;
				}

				if ( isReversal && val( arguments.reversing.original.officePaymentId ) > 0 ) {
					var undone = variables.payments.reverseFromTrust( arguments.firmId, arguments.user, arguments.reversing.original.officePaymentId, arguments.reversing.reason );

					if ( !undone.isEmpty() ) {
						changes.append( { "action" : "update", "resourceType" : "payment", "id" : undone.before.id, "before" : undone.before, "after" : undone.after } );
					}
				}

				if ( !isReversal && invoiceId > 0 ) {
					var office = variables.payments.recordFromTrust(
						arguments.firmId,
						arguments.user,
						invoiceId,
						arguments.data.amount,
						arguments.data.transactionDate,
						"Trust payment #arguments.data.transactionNumber#",
						arguments.moves[ 1 ].ledger.personName
					);

					arguments.data[ "officePaymentId" ] = office.id;
					changes.append( { "action" : "create", "resourceType" : "payment", "id" : office.id, "before" : {}, "after" : office } );
				}

				made = variables.transactions.insert( arguments.firmId, arguments.data );

				for ( move in arguments.moves ) {
					variables.entries.insert( arguments.firmId, { "transactionId" : made.id, "ledgerId" : move.ledger.id, "amount" : move.amount } );
				}

				if ( isReversal ) {
					var marked = variables.transactions.updateInFirm( arguments.firmId, arguments.reversing.original.id, arguments.reversing.version, { "status" : "reversed" } );

					changes.append( { "action" : "update", "resourceType" : "trust_transaction", "id" : marked.id, "before" : arguments.reversing.original, "after" : marked } );
				}

				if ( !arguments.prepared.isEmpty() ) {
					var decided = variables.paymentRequests.updateInFirm( arguments.firmId, arguments.prepared.request.id, arguments.prepared.version, {
						"status"          : "authorised",
						"decidedAt"       : now(),
						"decidedByUserId" : val( arguments.user.id ),
						"decidedByName"   : arguments.user.name,
						"transactionId"   : made.id
					} );

					changes.append( { "action" : "update", "resourceType" : "trust_payment_request", "id" : decided.id, "before" : arguments.prepared.request, "after" : decided } );
				}

				for ( move in arguments.moves ) {
					note( arguments.firmId, arguments.user, move.ledger.matterId, summaryOf( made, move ) );
				}

				posting = get( arguments.firmId, arguments.user, made.id );

				var logged = duplicate( posting );

				logged[ "ledgersInDebit" ] = inDebit;
				arguments.audit( "create", "trust_transaction", made.id, {}, logged );

				// What the posting changed besides: the original it reversed, its request, an office payment it made or reversed.
				for ( var changed in changes ) {
					arguments.audit( changed.action, changed.resourceType, changed.id, changed.before, changed.after );
				}
			}
		} catch ( any e ) {
			// The same key sent twice at once: the second insert lost to the first.
			if ( ( e.type ?: "" ) == "Records.AlreadyExists" ) {
				var winner = repeatOf( arguments.firmId, arguments.user, arguments.key, arguments.data.kind, isReversal ? arguments.reversing.original.id : 0 );

				if ( !winner.isEmpty() ) {
					return winner;
				}
			}

			rethrow;
		}

		return { "transaction" : posting, "repeated" : false, "ledgersInDebit" : inDebit };
	}

	/** With the day it should have been recorded by, and whether it was recorded after that. */
	private struct function withDeadline( required struct record, required struct daysOff ){
		arguments.record[ "recordBy" ]     = variables.workingDays.recordBy( arguments.record.transactionDate, arguments.daysOff );
		arguments.record[ "recordedLate" ] = compare( arguments.record.recordedOn, arguments.record.recordBy ) > 0;

		return arguments.record;
	}

	private function refuseReconciled( required numeric firmId, required numeric accountId, required string onDate, required string field ){
		var reconciledTo = variables.reconciliations.latestPeriodEnd( arguments.firmId, arguments.accountId );

		if ( len( reconciledTo ) && compare( arguments.onDate, reconciledTo ) <= 0 ) {
			throw(
				type         = variables.ERROR,
				message      = "This account is reconciled to #reconciledTo#. Date the transaction after that.",
				extendedInfo = arguments.field
			);
		}
	}

	/**
	 * Money out lowers the balance on its date and every day after it, so the
	 * lowest balance from that date on is what must stay above nothing: a
	 * back-dated payment cannot overdraw the ledger as it stood then.
	 */
	private function refuseOverdraw( required numeric firmId, required struct ledger, required string amount, required string onDate ){
		var lowest = variables.ledgers.lowestFrom( arguments.firmId, arguments.ledger.id, arguments.onDate );

		if ( variables.money.compareAmounts( variables.money.add( lowest, arguments.amount ), 0 ) < 0 ) {
			throw(
				type         = variables.ERROR,
				message      = "Trust ledger #arguments.ledger.ledgerNumber# holds only $#lowest# from that date on. A ledger cannot be overdrawn.",
				extendedInfo = "amount"
			);
		}
	}

	private function refuseBeyondAuthority( required struct authority, required string amount ){
		if ( variables.money.compareAmounts( arguments.amount, arguments.authority.remaining ) > 0 ) {
			throw( type = variables.ERROR, message = "The authority has only $#arguments.authority.remaining# left to use.", extendedInfo = "amount" );
		}
	}

	private string function summaryOf( required struct made, required struct move ){
		var label = arguments.made.kind == "receipt" ? "Trust receipt" : ( arguments.made.kind == "payment" ? "Trust payment" : "Trust transfer" );

		return "#label# #arguments.made.transactionNumber# of $#variables.money.add( arguments.move.amount, 0 )# on ledger #arguments.move.ledger.ledgerNumber#";
	}

	/** The request field that holds a posting's date. */
	private string function dateField( required string kind, required boolean isReversal ){
		if ( arguments.isReversal ) {
			return "reversedOn";
		}

		var fields = { "receipt" : "receivedOn", "payment" : "paidOn", "transfer" : "transferredOn" };

		return fields[ arguments.kind ];
	}

	string function readKey( required string given ){
		var key = trim( arguments.given );

		if ( !len( key ) ) {
			throw( type = variables.ERROR, message = "Send an Idempotency-Key header, so a repeated request cannot post twice.", extendedInfo = "idempotencyKey" );
		}

		if ( len( key ) > 100 ) {
			throw( type = variables.ERROR, message = "An Idempotency-Key is at most 100 characters.", extendedInfo = "idempotencyKey" );
		}

		return key;
	}

	/**
	 * The posting this key already made, as `{ transaction, repeated: true }`,
	 * or {}. A key belongs to one request: used by someone else, for another
	 * kind of posting, or to reverse another transaction, it is refused (409)
	 * rather than answered with a posting the caller did not ask for.
	 *
	 * @kind        The kind being posted, or "" for a reversal (its kind is the original's).
	 * @reversesId  For a reversal, the transaction being reversed; 0 otherwise.
	 */
	private struct function repeatOf(
		required numeric firmId,
		required struct user,
		required string key,
		required string kind,
		numeric reversesId = 0
	){
		var found = variables.transactions.findByKey( arguments.firmId, arguments.key );

		if ( found.isEmpty() ) {
			if ( !variables.paymentRequests.findByKey( arguments.firmId, arguments.key ).isEmpty() ) {
				throw( type = "Trust.KeyInUse", message = "This Idempotency-Key was already used for a different posting. Send a new key." );
			}

			return {};
		}

		var sameRequest = val( found.preparedByUserId ) == val( arguments.user.id )
			&& ( !len( arguments.kind ) || found.kind == arguments.kind )
			&& val( found.reversesId ) == arguments.reversesId;

		if ( !sameRequest ) {
			throw( type = "Trust.KeyInUse", message = "This Idempotency-Key was already used for a different posting. Send a new key." );
		}

		var shown = get( arguments.firmId, arguments.user, found.id );

		if ( shown.isEmpty() ) {
			throw( type = "Trust.NotFound", message = "No such trust transaction." );
		}

		return { "transaction" : shown, "repeated" : true, "ledgersInDebit" : [] };
	}

	private struct function requireLedger( required numeric firmId, required struct user, required struct input, required string field ){
		var id     = reader.readId( reader.valueOf( arguments.input, arguments.field ), arguments.field, variables.ERROR );
		var ledger = variables.accountService.visibleLedger( arguments.firmId, arguments.user, id );

		if ( id == 0 || ledger.isEmpty() ) {
			throw( type = variables.ERROR, message = "Choose a trust ledger of this firm.", extendedInfo = arguments.field );
		}

		if ( ledger.status != "open" ) {
			throw( type = variables.STATE, message = "Trust ledger #ledger.ledgerNumber# is closed." );
		}

		return ledger;
	}

	/** The active authority on this ledger that covers this withdrawal, or throws (field authorityId). */
	private struct function requireAuthority(
		required numeric firmId,
		required struct input,
		required struct ledger,
		required string onDate,
		required string payee
	){
		var id        = reader.readId( reader.valueOf( arguments.input, "authorityId" ), "authorityId", variables.ERROR );
		var authority = id > 0 ? variables.authorities.findDetailed( arguments.firmId, id ) : {};

		if ( authority.isEmpty() || authority.ledgerId != arguments.ledger.id ) {
			throw( type = variables.ERROR, message = "Choose the written authority on this ledger that this withdrawal relies on.", extendedInfo = "authorityId" );
		}

		if ( authority.status != "active" ) {
			throw( type = variables.ERROR, message = "This authority has been revoked.", extendedInfo = "authorityId" );
		}

		if ( compare( arguments.onDate, authority.effectiveOn ) < 0 ) {
			throw( type = variables.ERROR, message = "This authority takes effect on #authority.effectiveOn#.", extendedInfo = "authorityId" );
		}

		// Counted again here: a holiday recorded since, or an authority from
		// before bills had a day given, can move the first day allowed.
		if ( authority.basis == "costs_bill" ) {
			var billGivenOn = len( authority.billGivenOn ) ? authority.billGivenOn : authority.givenOn;
			var firstDay    = variables.workingDays.firstCostsDay( billGivenOn, variables.workingDays.daysOff( arguments.firmId ) );

			if ( compare( arguments.onDate, firstDay ) < 0 ) {
				throw( type = variables.ERROR, message = "The person has 7 business days to object to the bill. Costs can be withdrawn on it from #firstDay#.", extendedInfo = "authorityId" );
			}
		}

		if ( len( authority.payeeName ) && len( arguments.payee ) && compareNoCase( trim( authority.payeeName ), trim( arguments.payee ) ) != 0 ) {
			throw( type = variables.ERROR, message = "This authority is for payment to #authority.payeeName# only.", extendedInfo = "payeeName" );
		}

		return authority;
	}

	private string function readPastDate( required struct input, required string field ){
		var given = reader.readDate( reader.valueOf( arguments.input, arguments.field ), arguments.field, variables.ERROR, true );

		if ( compare( given, variables.clock.today() ) > 0 ) {
			throw( type = variables.ERROR, message = "This date has not happened yet.", extendedInfo = arguments.field );
		}

		return given;
	}

	private struct function cleanFilters( required numeric firmId, required struct user, required struct input ){
		var filters   = {};
		var accountId = reader.readId( reader.valueOf( arguments.input, "trustAccountId" ), "trustAccountId", variables.ERROR );
		var ledgerId  = reader.readId( reader.valueOf( arguments.input, "ledgerId" ), "ledgerId", variables.ERROR );
		var kind      = reader.valueOf( arguments.input, "kind" );
		var fromDate  = reader.readDate( reader.valueOf( arguments.input, "from" ), "from", variables.ERROR );
		var toDate    = reader.readDate( reader.valueOf( arguments.input, "to" ), "to", variables.ERROR );

		if ( accountId > 0 ) {
			filters[ "trustAccountId" ] = accountId;
		}

		if ( ledgerId > 0 ) {
			if ( variables.accountService.visibleLedger( arguments.firmId, arguments.user, ledgerId ).isEmpty() ) {
				throw( type = "Trust.NotFound", message = "No such ledger." );
			}

			filters[ "ledgerId" ] = ledgerId;
		}

		if ( len( kind ) ) {
			filters[ "kind" ] = reader.readChoice( kind, variables.KINDS, "kind", variables.ERROR );
		}

		if ( len( fromDate ) ) {
			filters[ "from" ] = fromDate;
		}

		if ( len( toDate ) ) {
			filters[ "to" ] = toDate;
		}

		return filters;
	}

	private function note( required numeric firmId, required struct user, required numeric matterId, required string summary ){
		variables.timeline.add(
			arguments.firmId,
			arguments.matterId,
			"trust",
			left( arguments.summary, 255 ),
			"",
			val( arguments.user.id ),
			arguments.user.name
		);
	}

}
