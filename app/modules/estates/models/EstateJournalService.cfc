/**
 * The estate's own account (plan E03): every amount in or out, in double
 * entry. It covers the whole estate wherever the money is held, and is not
 * trust accounting: money held in the firm's trust account is recorded there
 * too, by the trust module.
 *
 *     kind               debit          credit
 *     realisation        cash           assets         an asset turned into money
 *     income             cash           income
 *     expense            expenses       cash
 *     liability_payment  liabilities    cash
 *     distribution       distributions  cash           on a line of the approved plan
 *     transfer_in_kind   distributions  assets         an asset handed to a beneficiary as it is
 *
 * Every posting runs in one database transaction: lock the estate, check
 * against what is true then, take the next number, write the journal and its
 * lines, then the change log. If any of it fails, nothing is posted.
 *
 * - **Never edited.** A mistake is reversed by a journal with the opposite
 *   lines, dated when it was reversed, and entered again.
 * - **Posted once.** Each takes an Idempotency-Key; a repeat gets the first
 *   one back.
 * - **Cash is never overdrawn**, on the day of the payment or on any day
 *   since. Only a reversal may do that (a sale that fell through), because
 *   it records what happened.
 * - **A distribution stays inside its plan and inside what is available**,
 *   checked again when it is paid: a debt found after the plan was approved
 *   stops the payment.
 */
component singleton {

	property name="journals"     inject="EstateJournalRepository@estates";
	property name="journalLines" inject="EstateJournalLineRepository@estates";
	property name="entitlements" inject="EstateEntitlementRepository@estates";
	property name="ledger"       inject="EstateLedger@estates";
	property name="estates"      inject="EstateService@estates";
	property name="estateRows"   inject="EstateRepository@estates";
	property name="input"        inject="EstateInput@estates";
	property name="reader"       inject="ValueReader@clients";
	property name="money"        inject="Money@billing";

	variables.ERROR    = "Estates.InvalidJournal";
	variables.POSTINGS = {
		"realisation"       : { debit : "cash", credit : "assets", label : "Asset realised" },
		"income"            : { debit : "cash", credit : "income", label : "Income received" },
		"expense"           : { debit : "expenses", credit : "cash", label : "Expense paid" },
		"liability_payment" : { debit : "liabilities", credit : "cash", label : "Debt paid" },
		"distribution"      : { debit : "distributions", credit : "cash", label : "Distribution paid" },
		"transfer_in_kind"  : { debit : "distributions", credit : "assets", label : "Asset handed to a beneficiary" }
	};
	// What each kind is about, sent as an id.
	variables.SUBJECTS = {
		"realisation"       : [ "assetId" ],
		"income"            : [],
		"expense"           : [],
		"liability_payment" : [ "liabilityId" ],
		"distribution"      : [ "distributionLineId" ],
		"transfer_in_kind"  : [ "assetId", "entitlementId" ]
	};
	// transfer_in_kind has its own endpoint, because it needs the approving permission.
	variables.KINDS    = [ "realisation", "income", "expense", "liability_payment", "distribution" ];

	/** The journal with its lines; {} when missing or hidden. */
	struct function get( required numeric firmId, required struct user, required numeric id ){
		var record = variables.estates.partOf( arguments.firmId, arguments.user, variables.journals, arguments.id );

		if ( !record.isEmpty() ) {
			record.delete( "idempotencyKey" );
			record[ "lines" ] = variables.journalLines.listForFirm( arguments.firmId, 0, 0, { "journal_id" : record.id } );
		}

		return record;
	}

	/**
	 * @input  estateId, kind, amount, journalDate, and by kind:
	 *         realisation: assetId, counterpartyName; income and expense: counterpartyName, description;
	 *         liability_payment: liabilityId; distribution: distributionLineId.
	 *         Optional: description, reference
	 * @return { journal, repeated }
	 */
	struct function create(
		required numeric firmId,
		required struct user,
		required struct input,
		required string idempotencyKey,
		required any audit
	){
		var estate = variables.estates.requireFrom( arguments.firmId, arguments.user, arguments.input );
		var kind   = reader.readChoice( reader.valueOf( arguments.input, "kind" ), variables.KINDS, "kind", variables.ERROR );

		return post( arguments.firmId, arguments.user, estate, kind, arguments.input, arguments.idempotencyKey, arguments.audit );
	}

	/**
	 * Hand an asset to a beneficiary as it is. It is recorded at the value
	 * given, and moves no cash.
	 *
	 * @estateId From the asset, already checked as visible
	 * @input    assetId, entitlementId, amount, journalDate, description?, reference?
	 */
	struct function transfer(
		required numeric firmId,
		required struct user,
		required numeric estateId,
		required struct input,
		required string idempotencyKey,
		required any audit
	){
		var estate = variables.estates.requireEstate( arguments.firmId, arguments.user, arguments.estateId );

		return post( arguments.firmId, arguments.user, estate, "transfer_in_kind", arguments.input, arguments.idempotencyKey, arguments.audit );
	}

	/** @input reason, reversedOn */
	struct function reverse(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input,
		required string idempotencyKey,
		required any audit
	){
		var key      = readKey( arguments.idempotencyKey );
		var original = get( arguments.firmId, arguments.user, arguments.id );

		if ( original.isEmpty() ) {
			throw( type = "Estates.NotFound", message = "No such estate entry." );
		}

		var reason = reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 400, variables.ERROR, true );
		var onDay  = variables.input.fields( arguments.input, [ { name : "reversedOn", day : "past", mandatory : true } ], variables.ERROR ).reversedOn;

		var data = {
			"kind"               : original.kind,
			"journalDate"        : onDay,
			"amount"             : original.amount,
			"counterpartyName"   : original.counterpartyName,
			"description"        : "Reverses entry #original.journalNumber#: #reason#",
			"assetId"            : original.assetId,
			"liabilityId"        : original.liabilityId,
			"entitlementId"      : original.entitlementId,
			"distributionLineId" : original.distributionLineId,
			"reversesId"         : original.id
		};
		var claim   = duplicate( data );
		var earlier = repeatOf( arguments.firmId, arguments.user, key, original.estateId, claim );

		if ( !earlier.isEmpty() ) {
			return earlier;
		}

		if ( len( original.reversesId ) ) {
			invalid( "status", "This is itself a reversal. Enter the original again instead." );
		}

		if ( compare( onDay, original.journalDate ) < 0 ) {
			invalid( "reversedOn", "The entry it reverses is dated #original.journalDate#." );
		}

		return write(
			arguments.firmId,
			arguments.user,
			original.estateId,
			data,
			claim,
			key,
			arguments.audit,
			() => {
				if ( variables.journals.findInFirm( firmId, original.id ).status != "posted" ) {
					invalid( "status", "This entry has already been reversed." );
				}
			},
			{ "before" : original, "version" : arguments.version }
		);
	}

	/* ----------------------------------------------------------- internals */

	private struct function post(
		required numeric firmId,
		required struct user,
		required struct estate,
		required string kind,
		required struct input,
		required string idempotencyKey,
		required any audit
	){
		var key   = readKey( arguments.idempotencyKey );
		var named = listFind( "income,expense", arguments.kind ) > 0;
		var data  = variables.input.fields(
			arguments.input,
			[
				{ name : "journalDate", day : "past", mandatory : true },
				{ name : "counterpartyName", max : 255, mandatory : named || arguments.kind == "realisation" },
				{ name : "description", max : 500, mandatory : named },
				{ name : "reference", max : 100 }
			],
			variables.ERROR
		);

		data[ "kind" ]   = arguments.kind;
		data[ "amount" ] = variables.money.read( reader.valueOf( arguments.input, "amount" ), "amount", variables.ERROR );

		var claim = duplicate( data );

		for ( var subject in variables.SUBJECTS[ arguments.kind ] ) {
			claim[ subject ] = reader.readId( reader.valueOf( arguments.input, subject ), subject, variables.ERROR );
		}

		var earlier = repeatOf( arguments.firmId, arguments.user, key, arguments.estate.id, claim );

		if ( !earlier.isEmpty() ) {
			return earlier;
		}

		var sent     = arguments.input;
		var firm     = arguments.firmId;
		var estateId = arguments.estate.id;

		return write( arguments.firmId, arguments.user, estateId, data, claim, key, arguments.audit, () => settle( firm, estateId, data, sent ) );
	}

	/**
	 * With the estate locked: check the posting against what is true now, and
	 * fill in what it is about. `data` is a struct, so this changes the caller's.
	 */
	private function settle( required numeric firmId, required numeric estateId, required struct data, required struct input ){
		var facts = arguments.data;
		var began = variables.estateRows.findInFirm( arguments.firmId, arguments.estateId ).dateOfDeath;

		if ( compare( facts.journalDate, began ) < 0 ) {
			invalid( "journalDate", "The estate began on #began#." );
		}

		switch ( facts.kind ) {
			case "realisation":
				var sold = heldAsset( arguments.firmId, arguments.estateId, arguments.input );

				facts[ "assetId" ] = sold.id;
				facts.description  = len( facts.description ) ? facts.description : sold.description;
				break;

			case "transfer_in_kind":
				var given  = heldAsset( arguments.firmId, arguments.estateId, arguments.input );
				var taker  = checkedEntitlement(
					arguments.firmId,
					arguments.estateId,
					reader.readId( reader.valueOf( arguments.input, "entitlementId" ), "entitlementId", variables.ERROR ),
					"entitlementId"
				);

				facts[ "assetId" ]       = given.id;
				facts[ "entitlementId" ] = taker.id;
				facts.counterpartyName   = taker.beneficiaryName;
				facts.description        = len( facts.description ) ? facts.description : given.description;
				break;

			case "liability_payment":
				var debtId = reader.readId( reader.valueOf( arguments.input, "liabilityId" ), "liabilityId", variables.ERROR );
				var debt   = variables.ledger.debtsOf( arguments.firmId, arguments.estateId ).filter( ( d ) => d.id == debtId );

				if ( debt.isEmpty() || debt[ 1 ].status == "rejected" ) {
					invalid( "liabilityId", "Choose a debt of this estate that has not been rejected." );
				}

				if ( variables.money.compareAmounts( facts.amount, debt[ 1 ].outstanding ) > 0 ) {
					invalid( "amount", "Only $#debt[ 1 ].outstanding# of this debt is outstanding." );
				}

				facts[ "liabilityId" ] = debtId;
				facts.counterpartyName = len( facts.counterpartyName ) ? facts.counterpartyName : debt[ 1 ].creditorName;
				facts.description      = len( facts.description ) ? facts.description : debt[ 1 ].description;
				break;

			case "distribution":
				settleDistribution( arguments.firmId, arguments.estateId, facts, arguments.input );
				break;
		}

		if ( variables.POSTINGS[ facts.kind ].credit == "cash" ) {
			var lowest = variables.journals.lowestCashFrom( arguments.firmId, arguments.estateId, facts.journalDate );

			if ( variables.money.compareAmounts( facts.amount, lowest ) > 0 ) {
				invalid( "amount", "The estate has only $#lowest# in hand from that day on." );
			}
		}
	}

	private function settleDistribution( required numeric firmId, required numeric estateId, required struct facts, required struct input ){
		var lineId = reader.readId( reader.valueOf( arguments.input, "distributionLineId" ), "distributionLineId", variables.ERROR );
		var plan   = {};
		var line   = {};

		for ( var candidate in variables.ledger.plansOf( arguments.firmId, arguments.estateId ) ) {
			for ( var part in candidate.lines ) {
				if ( part.id == lineId && candidate.status == "approved" ) {
					plan = candidate;
					line = part;
				}
			}
		}

		if ( line.isEmpty() ) {
			invalid( "distributionLineId", "Choose a line of this estate's approved distribution plan." );
		}

		var taker = checkedEntitlement( arguments.firmId, arguments.estateId, line.entitlementId, "distributionLineId" );
		var ready = variables.ledger.available( arguments.firmId, arguments.estateId, plan.reserveAmount );

		if ( compare( arguments.facts.journalDate, plan.approvedOn ) < 0 ) {
			invalid( "journalDate", "The plan was approved on #plan.approvedOn#." );
		}

		if ( variables.money.compareAmounts( arguments.facts.amount, line.remaining ) > 0 ) {
			invalid( "amount", "The plan has only $#line.remaining# left for #line.beneficiaryName#." );
		}

		if ( variables.money.compareAmounts( arguments.facts.amount, ready ) > 0 ) {
			invalid( "amount", "Only $#ready# is available after debts and the reserve." );
		}

		arguments.facts[ "distributionLineId" ] = line.id;
		arguments.facts[ "entitlementId" ]      = taker.id;
		arguments.facts[ "counterpartyName" ]   = taker.beneficiaryName;

		if ( !len( arguments.facts.description ) ) {
			arguments.facts[ "description" ] = left( taker.entitlement, 500 );
		}
	}

	private struct function heldAsset( required numeric firmId, required numeric estateId, required struct input ){
		var assetId = reader.readId( reader.valueOf( arguments.input, "assetId" ), "assetId", variables.ERROR );
		var found   = variables.ledger.assetsOf( arguments.firmId, arguments.estateId ).filter( ( a ) => a.id == assetId );

		if ( found.isEmpty() || !found[ 1 ].inEstate || found[ 1 ].status != "held" ) {
			invalid( "assetId", "Choose an asset the estate still holds." );
		}

		return found[ 1 ];
	}

	private struct function checkedEntitlement( required numeric firmId, required numeric estateId, required numeric id, required string field ){
		var found = arguments.id > 0 ? variables.entitlements.findInFirm( arguments.firmId, arguments.id ) : {};

		if ( found.isEmpty() || found.estateId != arguments.estateId ) {
			invalid( arguments.field, "Choose a beneficiary of this estate." );
		}

		if ( !len( found.verifiedAt ) ) {
			invalid( arguments.field, "Nobody has checked what #found.beneficiaryName# is entitled to." );
		}

		return found;
	}

	/**
	 * Write one journal. See the component comment for the order.
	 *
	 * @claim     What was asked for, to tell a repeat from a different entry
	 * @check     Run with the estate locked; may finish `data`, or refuse.
	 * @reversing For a reversal: { before, version } of the original.
	 */
	private struct function write(
		required numeric firmId,
		required struct user,
		required numeric estateId,
		required struct data,
		required struct claim,
		required string key,
		required any audit,
		required any check,
		struct reversing = {}
	){
		var sides  = variables.POSTINGS[ arguments.data.kind ];
		var undo   = !arguments.reversing.isEmpty();
		var posted = {};

		try {
			transaction {
				variables.estates.lockOpen( arguments.firmId, arguments.estateId, "record its money" );
				arguments.check();

				structAppend( arguments.data, {
					"estateId"       : arguments.estateId,
					"journalNumber"  : variables.journals.nextNumber( arguments.firmId, arguments.estateId ),
					"status"         : "posted",
					"idempotencyKey" : arguments.key,
					"postedByUserId" : val( arguments.user.id ),
					"postedByName"   : left( arguments.user.name, 150 )
				} );

				var made = variables.journals.insert( arguments.firmId, arguments.data );

				variables.journalLines.insert( arguments.firmId, { "journalId" : made.id, "account" : undo ? sides.credit : sides.debit, "debit" : made.amount, "credit" : "0" } );
				variables.journalLines.insert( arguments.firmId, { "journalId" : made.id, "account" : undo ? sides.debit : sides.credit, "debit" : "0", "credit" : made.amount } );
				posted = get( arguments.firmId, arguments.user, made.id );
				arguments.audit( "create", "estate_journal", made.id, {}, posted );

				if ( undo ) {
					variables.journals.updateInFirm( arguments.firmId, arguments.reversing.before.id, arguments.reversing.version, { "status" : "reversed" } );
					arguments.audit(
						"update",
						"estate_journal",
						arguments.reversing.before.id,
						arguments.reversing.before,
						get( arguments.firmId, arguments.user, arguments.reversing.before.id )
					);
				}

				variables.estates.note( arguments.firmId, arguments.user, arguments.estateId, "Estate account entry #made.journalNumber#: #undo ? 'reversal' : sides.label#" );
			}
		} catch ( any e ) {
			// The same request sent twice at once: whatever the second was refused for (the key is taken, the
			// asset is already sold), the first one's entry is its answer.
			var winner = repeatOf( arguments.firmId, arguments.user, arguments.key, arguments.estateId, arguments.claim );

			if ( !winner.isEmpty() ) {
				return winner;
			}

			rethrow;
		}

		return { "journal" : posted, "repeated" : false };
	}

	private string function readKey( required string given ){
		if ( !len( arguments.given ) || len( arguments.given ) > 100 ) {
			invalid( "idempotencyKey", "Send an Idempotency-Key header of 1 to 100 characters, so a repeated request cannot post twice." );
		}

		return arguments.given;
	}

	/**
	 * What this key already posted, as `{ journal, repeated: true }`, or {}.
	 * A key used by someone else or for anything different is refused (409)
	 * rather than answered with an entry the caller did not ask for.
	 */
	private struct function repeatOf(
		required numeric firmId,
		required struct user,
		required string key,
		required numeric estateId,
		required struct claim
	){
		var found = variables.journals.findByKey( arguments.firmId, arguments.key );

		if ( found.isEmpty() ) {
			return {};
		}

		var same = val( found.postedByUserId ) == val( arguments.user.id )
			&& found.estateId == arguments.estateId
			&& val( found.reversesId ) == val( arguments.claim.reversesId ?: 0 );

		// A part left blank was filled in when it was posted.
		for ( var part in arguments.claim ) {
			if ( len( arguments.claim[ part ] ) && compare( found[ part ], arguments.claim[ part ] ) != 0 ) {
				same = false;
			}
		}

		if ( !same ) {
			throw( type = "Estates.KeyInUse", message = "This Idempotency-Key was already used for a different entry. Send a new key." );
		}

		return { "journal" : get( arguments.firmId, arguments.user, found.id ), "repeated" : true };
	}

	private function invalid( required string field, required string message ){
		throw( type = variables.ERROR, message = arguments.message, extendedInfo = arguments.field );
	}

}
