/**
 * The monthly reconciliation of a trust account (plan module C05; Uniform
 * General Rules r 48 as we read it: at each month end, a reconciliation of
 * the bank statement balance with the cash book, and a trial balance of the
 * ledgers, prepared within 15 working days and kept).
 *
 * The person reconciling enters the bank's figures: the statement balance at
 * the period end, deposits not yet on the statement, and payments not yet
 * presented, with any other adjustment explained. The system works out the
 * cash book balance and the ledger trial balance at the same date from the
 * postings, and whether all three agree. A reconciliation is kept as made:
 * it is never edited, and one per account and month end. Another person with
 * the permission can record that they reviewed it.
 *
 * This records a reconciliation; it does not decide that one is adequate,
 * and it does not track the 15 working days (business days need a holiday
 * calendar we do not have).
 */
component singleton {

	property name="reconciliations" inject="TrustReconciliationRepository@trust";
	property name="ledgers"         inject="TrustLedgerRepository@trust";
	property name="transactions"    inject="TrustTransactionRepository@trust";
	property name="accountService"  inject="TrustAccountService@trust";
	property name="accounts"        inject="TrustAccountRepository@trust";
	property name="reader"          inject="ValueReader@clients";
	property name="money"           inject="Money@billing";
	property name="clock"           inject="Clock@billing";

	variables.ERROR = "Trust.InvalidInput";
	variables.STATE = "Trust.InvalidState";

	array function list( required numeric firmId, required struct input ){
		var accountId = reader.readId( reader.valueOf( arguments.input, "trustAccountId" ), "trustAccountId", variables.ERROR );

		return variables.reconciliations.search( arguments.firmId, accountId );
	}

	struct function get( required numeric firmId, required numeric id ){
		return arguments.id > 0 ? variables.reconciliations.findInFirm( arguments.firmId, arguments.id ) : {};
	}

	/**
	 * Work out where the account stood at a date, without saving anything:
	 * the cash book balance, the trial balance and ledgers in debit. For the
	 * screen, before the bank's figures are entered.
	 *
	 * @input trustAccountId, periodEnd
	 */
	struct function preview( required numeric firmId, required struct input ){
		var account   = requireAccount( arguments.firmId, arguments.input );
		var periodEnd = readPeriodEnd( arguments.input );
		var trial     = variables.ledgers.trialBalance( arguments.firmId, account.id, periodEnd );

		return {
			"trustAccountId"     : account.id,
			"periodEnd"          : periodEnd,
			"cashBookBalance"    : variables.transactions.cashBookBalance( arguments.firmId, account.id, periodEnd ),
			"ledgerTrialBalance" : trial.total,
			"ledgersInDebit"     : trial.inDebit
		};
	}

	/**
	 * @input trustAccountId, periodEnd, statementBalance, and optionally
	 *        outstandingDeposits, unpresentedPayments, otherAdjustments
	 *        (signed), adjustmentsNote (required with otherAdjustments)
	 */
	struct function create( required numeric firmId, required struct user, required struct input ){
		var account   = requireAccount( arguments.firmId, arguments.input );
		var periodEnd = readPeriodEnd( arguments.input );
		var statement = variables.money.read( reader.valueOf( arguments.input, "statementBalance" ), "statementBalance", variables.ERROR, true, true );
		var deposits  = readOptional( arguments.input, "outstandingDeposits", false );
		var presented = readOptional( arguments.input, "unpresentedPayments", false );
		var other     = readOptional( arguments.input, "otherAdjustments", true );
		var note      = reader.readText( reader.valueOf( arguments.input, "adjustmentsNote" ), "adjustmentsNote", 1000, variables.ERROR );

		if ( !variables.money.isZero( other ) && !len( note ) ) {
			throw( type = variables.ERROR, message = "Explain any other adjustment.", extendedInfo = "adjustmentsNote" );
		}

		var adjusted = variables.money.add( variables.money.subtract( variables.money.add( statement, deposits ), presented ), other );
		var made     = {};

		transaction {
			// Postings hold the account's row: none can land while the figures are taken.
			variables.accounts.lockRow( arguments.firmId, account.id );

			var cashBook = variables.transactions.cashBookBalance( arguments.firmId, account.id, periodEnd );
			var trial    = variables.ledgers.trialBalance( arguments.firmId, account.id, periodEnd );

			made = variables.reconciliations.insert( arguments.firmId, {
				"trustAccountId"      : account.id,
				"periodEnd"           : periodEnd,
				"statementBalance"    : statement,
				"outstandingDeposits" : deposits,
				"unpresentedPayments" : presented,
				"otherAdjustments"    : other,
				"adjustmentsNote"     : note,
				"adjustedBankBalance" : adjusted,
				"cashBookBalance"     : cashBook,
				"ledgerTrialBalance"  : trial.total,
				"ledgersInDebit"      : trial.inDebit,
				"balanced"            : variables.money.compareAmounts( adjusted, cashBook ) == 0
					&& variables.money.compareAmounts( cashBook, trial.total ) == 0
					&& trial.inDebit == 0,
				"preparedOn"          : variables.clock.today(),
				"preparedByUserId"    : val( arguments.user.id ),
				"preparedByName"      : arguments.user.name
			} );
		}

		return made;
	}

	/** Someone other than the preparer records that they reviewed it. @input note? */
	struct function review( required numeric firmId, required struct user, required numeric id, required numeric version, required struct input ){
		var current = get( arguments.firmId, arguments.id );

		if ( current.isEmpty() ) {
			throw( type = "Trust.NotFound", message = "No such reconciliation." );
		}

		if ( len( current.reviewedAt ) ) {
			throw( type = variables.STATE, message = "This reconciliation has already been reviewed." );
		}

		if ( val( current.preparedByUserId ) == val( arguments.user.id ) ) {
			throw( type = variables.STATE, message = "Someone other than the person who prepared it reviews a reconciliation." );
		}

		return variables.reconciliations.updateInFirm( arguments.firmId, current.id, arguments.version, {
			"reviewedAt"       : now(),
			"reviewedByUserId" : val( arguments.user.id ),
			"reviewedByName"   : arguments.user.name,
			"reviewNote"       : reader.readText( reader.valueOf( arguments.input, "note" ), "note", 1000, variables.ERROR )
		} );
	}

	/* ----------------------------------------------------------- internals */

	private struct function requireAccount( required numeric firmId, required struct input ){
		var id      = reader.readId( reader.valueOf( arguments.input, "trustAccountId" ), "trustAccountId", variables.ERROR );
		var account = id > 0 ? variables.accounts.findInFirm( arguments.firmId, id ) : {};

		if ( account.isEmpty() ) {
			throw( type = variables.ERROR, message = "Choose a trust account of this firm.", extendedInfo = "trustAccountId" );
		}

		return account;
	}

	/** A month end that has passed. */
	private string function readPeriodEnd( required struct input ){
		var periodEnd = reader.readDate( reader.valueOf( arguments.input, "periodEnd" ), "periodEnd", variables.ERROR, true );
		var day       = createDate( val( left( periodEnd, 4 ) ), val( mid( periodEnd, 6, 2 ) ), 1 );

		if ( val( right( periodEnd, 2 ) ) != daysInMonth( day ) ) {
			throw( type = variables.ERROR, message = "A reconciliation is made to the last day of a month.", extendedInfo = "periodEnd" );
		}

		if ( compare( periodEnd, variables.clock.today() ) >= 0 ) {
			throw( type = variables.ERROR, message = "Reconcile a month once it has ended.", extendedInfo = "periodEnd" );
		}

		return periodEnd;
	}

	private string function readOptional( required struct input, required string field, required boolean allowNegative ){
		var given = reader.valueOf( arguments.input, arguments.field );

		if ( isSimpleValue( given ) && !len( trim( given ) ) ) {
			return "0.00";
		}

		return variables.money.read( given, arguments.field, variables.ERROR, true, arguments.allowNegative );
	}

}
