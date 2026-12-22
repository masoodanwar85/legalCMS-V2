/**
 * The law practice's trust accounts, the ledgers in them, and the trust
 * account statements given from those ledgers (plan module C05).
 *
 * - An account's name must say it is a law practice trust account (Uniform
 *   General Rules r 35, as we read it: the name includes the practice's name
 *   and "law practice trust account" or "law practice trust a/c"). We check
 *   the phrase; the practice's name is the user's to include.
 * - A ledger is kept for each person in each matter (r 47(1)); its title
 *   carries the person's name and address and a description of the matter
 *   (r 47(2)). Ledgers are numbered per account.
 * - A ledger or an account is closed only when it holds nothing, and a
 *   closed one takes no more transactions. Nothing is ever deleted.
 * - A statement shows the ledger's transactions over a period and its
 *   balance (r 52(3)); recording one keeps the figures it showed.
 */
component singleton {

	property name="accounts"   inject="TrustAccountRepository@trust";
	property name="ledgers"    inject="TrustLedgerRepository@trust";
	property name="statements" inject="TrustStatementRepository@trust";
	property name="authorities" inject="TrustAuthorityRepository@trust";
	property name="parts"      inject="MatterPartsRepository@matters";
	property name="walls"      inject="MatterAccessService@matters";
	property name="timeline"   inject="MatterEventRepository@matters";
	property name="reader"     inject="ValueReader@clients";
	property name="money"      inject="Money@billing";
	property name="clock"      inject="Clock@billing";

	variables.ERROR    = "Trust.InvalidInput";
	variables.STATE    = "Trust.InvalidState";
	variables.REASONS  = [ "completion", "request", "annual", "other" ];
	variables.STATUSES = [ "open", "closed" ];

	/* ----------------------------------------------------------- accounts */

	array function listAccounts( required numeric firmId ){
		return variables.accounts.listForFirm( arguments.firmId );
	}

	struct function getAccount( required numeric firmId, required numeric id ){
		return arguments.id > 0 ? variables.accounts.findInFirm( arguments.firmId, arguments.id ) : {};
	}

	/** @input accountName, institutionName, bsb, accountNumber, openedOn, note? */
	struct function createAccount( required numeric firmId, required struct user, required struct input ){
		var data = cleanAccount( arguments.input, true );

		data[ "openedOn" ]        = reader.readDate( reader.valueOf( arguments.input, "openedOn" ), "openedOn", variables.ERROR, true );
		data[ "bsb" ]             = readBsb( reader.valueOf( arguments.input, "bsb" ) );
		data[ "accountNumber" ]   = readAccountNumber( reader.valueOf( arguments.input, "accountNumber" ) );
		data[ "accountKind" ]     = "general";
		data[ "status" ]          = "open";
		data[ "createdByUserId" ] = val( arguments.user.id );
		data[ "createdByName" ]   = arguments.user.name;

		notFuture( data.openedOn, "openedOn" );

		return variables.accounts.insert( arguments.firmId, data );
	}

	/** The name, bank and note only: the BSB and number identify the account and do not change. */
	struct function updateAccount( required numeric firmId, required numeric id, required numeric version, required struct input ){
		var current = requireAccount( arguments.firmId, arguments.id );

		return variables.accounts.updateInFirm( arguments.firmId, current.id, arguments.version, cleanAccount( arguments.input, false ) );
	}

	/** @input closedOn (today) */
	struct function closeAccount( required numeric firmId, required numeric id, required numeric version, required struct input ){
		var current = requireAccount( arguments.firmId, arguments.id );

		if ( current.status != "open" ) {
			throw( type = variables.STATE, message = "This trust account is already closed." );
		}

		var closedOn = readDateOrToday( arguments.input, "closedOn" );
		var updated  = {};

		transaction {
			variables.accounts.lockRow( arguments.firmId, current.id );

			if ( variables.ledgers.nonZeroCount( arguments.firmId, current.id ) > 0 ) {
				throw( type = variables.STATE, message = "Some ledgers in this account still hold money. A trust account can close only when every ledger is at nothing." );
			}

			updated = variables.accounts.updateInFirm( arguments.firmId, current.id, arguments.version, { "status" : "closed", "closedOn" : closedOn } );
		}

		return updated;
	}

	/** An open account of this firm, or throws (field trustAccountId). */
	struct function requireOpenAccount( required numeric firmId, required numeric id ){
		var found = arguments.id > 0 ? variables.accounts.findInFirm( arguments.firmId, arguments.id ) : {};

		if ( found.isEmpty() || found.status != "open" ) {
			throw( type = variables.ERROR, message = "Choose an open trust account of this firm.", extendedInfo = "trustAccountId" );
		}

		return found;
	}

	/* ----------------------------------------------------------- ledgers */

	numeric function countLedgers( required numeric firmId, required struct user, required struct input ){
		return variables.ledgers.countSearch( arguments.firmId, val( arguments.user.id ), ledgerFilters( arguments.firmId, arguments.user, arguments.input ) );
	}

	/** @input trustAccountId, matterId, status, inDebit, nonZero, asOf */
	array function listLedgers( required numeric firmId, required struct user, required struct input, numeric limit = 25, numeric offset = 0 ){
		return variables.ledgers.search(
			arguments.firmId,
			val( arguments.user.id ),
			ledgerFilters( arguments.firmId, arguments.user, arguments.input ),
			arguments.limit,
			arguments.offset
		);
	}

	/**
	 * What the ledgers the user may see hold altogether, and in each open
	 * account. A ledger in debit is counted, because the total hides it.
	 */
	struct function totals( required numeric firmId, required struct user ){
		var accounts = variables.ledgers.totalsByAccount( arguments.firmId, val( arguments.user.id ) );

		return {
			"held"     : variables.money.sum( accounts.map( ( a ) => a.held ) ),
			"inDebit"  : javacast( "int", accounts.reduce( ( n, a ) => n + a.inDebit, 0 ) ),
			"accounts" : accounts
		};
	}

	/**
	 * The ledger with its entries and running balance, its authorities and
	 * the statements given; {} when missing or behind a wall.
	 *
	 * @input from?, to? (yyyy-mm-dd) to show one period, with the balance
	 *        brought forward from before it.
	 */
	struct function getLedger( required numeric firmId, required struct user, required numeric id, struct input = {} ){
		var found = visibleLedger( arguments.firmId, arguments.user, arguments.id );

		if ( found.isEmpty() ) {
			return {};
		}

		var fromDate = reader.readDate( reader.valueOf( arguments.input, "from" ), "from", variables.ERROR );
		var toDate   = reader.readDate( reader.valueOf( arguments.input, "to" ), "to", variables.ERROR );

		if ( len( fromDate ) && len( toDate ) && compare( toDate, fromDate ) < 0 ) {
			throw( type = variables.ERROR, message = "The end of the period cannot be before its start.", extendedInfo = "to" );
		}

		found[ "openingBalance" ] = len( fromDate ) ? variables.ledgers.balanceBefore( arguments.firmId, found.id, fromDate ) : "0.00";
		found[ "entries" ]        = variables.ledgers.entries( arguments.firmId, found.id, fromDate, toDate, val( arguments.user.id ) );
		found[ "closingBalance" ] = found.entries.isEmpty() ? found.openingBalance : found.entries[ found.entries.len() ].balance;
		found[ "authorities" ]    = variables.authorities.forLedger( arguments.firmId, found.id );
		found[ "statements" ]     = variables.statements.listForFirm( arguments.firmId, 0, 0, { "ledger_id" : found.id } );

		return found;
	}

	/** The ledger with its balance now, or {} when missing or behind a wall. */
	struct function visibleLedger( required numeric firmId, required struct user, required numeric id ){
		var found = arguments.id > 0 ? variables.ledgers.findDetailed( arguments.firmId, arguments.id ) : {};

		if ( found.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, found.matterId ) ) {
			return {};
		}

		return found;
	}

	/**
	 * @input trustAccountId, matterId, personName, personAddress, and
	 *        optionally clientId (a client of the matter), matterDescription
	 *        (the matter's title)
	 */
	struct function createLedger( required numeric firmId, required struct user, required struct input ){
		var account  = requireOpenAccount( arguments.firmId, reader.readId( reader.valueOf( arguments.input, "trustAccountId" ), "trustAccountId", variables.ERROR ) );
		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );

		if ( matterId == 0 ) {
			throw( type = variables.ERROR, message = "This field is required.", extendedInfo = "matterId" );
		}

		var matter   = variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );
		var clientId = reader.readId( reader.valueOf( arguments.input, "clientId" ), "clientId", variables.ERROR );

		if ( clientId > 0 && !isClientOf( arguments.firmId, matterId, clientId ) ) {
			throw( type = variables.ERROR, message = "Choose a client of this matter.", extendedInfo = "clientId" );
		}

		var description = reader.readText( reader.valueOf( arguments.input, "matterDescription" ), "matterDescription", 500, variables.ERROR );

		if ( !len( description ) ) {
			description = left( "#matter.matterNumber# #matter.title#", 500 );
		}

		var data = {
			"trustAccountId"    : account.id,
			"matterId"          : matterId,
			"clientId"          : clientId,
			"personName"        : reader.readText( reader.valueOf( arguments.input, "personName" ), "personName", 255, variables.ERROR, true ),
			"personAddress"     : reader.readText( reader.valueOf( arguments.input, "personAddress" ), "personAddress", 500, variables.ERROR, true ),
			"matterDescription" : description,
			"status"            : "open",
			"createdByUserId"   : val( arguments.user.id ),
			"createdByName"     : arguments.user.name
		};
		var made = {};

		transaction {
			// The account's row orders numbering: two ledgers opened at once get different numbers.
			variables.accounts.lockRow( arguments.firmId, account.id );

			if ( variables.accounts.findInFirm( arguments.firmId, account.id ).status != "open" ) {
				throw( type = variables.STATE, message = "This trust account is closed." );
			}

			data[ "ledgerNumber" ] = variables.ledgers.nextNumber( arguments.firmId, account.id );
			made = variables.ledgers.insert( arguments.firmId, data );
			note( arguments.firmId, arguments.user, matterId, "Trust ledger #made.ledgerNumber# opened for #made.personName#" );
		}

		return visibleLedger( arguments.firmId, arguments.user, made.id );
	}

	/** @input closedOn (today) */
	struct function closeLedger( required numeric firmId, required struct user, required numeric id, required numeric version, required struct input ){
		var current = visibleLedger( arguments.firmId, arguments.user, arguments.id );

		if ( current.isEmpty() ) {
			throw( type = "Trust.NotFound", message = "No such ledger." );
		}

		if ( current.status != "open" ) {
			throw( type = variables.STATE, message = "This ledger is already closed." );
		}

		var closedOn = readDateOrToday( arguments.input, "closedOn" );

		transaction {
			// Postings hold the account's row; holding it here means none lands while we check.
			variables.accounts.lockRow( arguments.firmId, current.trustAccountId );

			if ( !variables.money.isZero( variables.ledgers.balanceOf( arguments.firmId, current.id ) ) ) {
				throw( type = variables.STATE, message = "This ledger still holds money. Pay it out or transfer it before closing the ledger." );
			}

			variables.ledgers.updateInFirm( arguments.firmId, current.id, arguments.version, { "status" : "closed", "closedOn" : closedOn } );
			note( arguments.firmId, arguments.user, current.matterId, "Trust ledger #current.ledgerNumber# closed" );
		}

		return visibleLedger( arguments.firmId, arguments.user, current.id );
	}

	/* ----------------------------------------------------------- statements */

	array function listStatements( required numeric firmId, required struct user, required numeric ledgerId ){
		var ledger = visibleLedger( arguments.firmId, arguments.user, arguments.ledgerId );

		if ( ledger.isEmpty() ) {
			throw( type = "Trust.NotFound", message = "No such ledger." );
		}

		return variables.statements.listForFirm( arguments.firmId, 0, 0, { "ledger_id" : ledger.id } );
	}

	/**
	 * Record that a statement was given, with the figures it showed.
	 *
	 * @input ledgerId, periodFrom, periodTo, reason (completion, request,
	 *        annual, other), sentToName (the ledger's person), issuedOn (today)
	 */
	struct function recordStatement( required numeric firmId, required struct user, required struct input ){
		var ledgerId = reader.readId( reader.valueOf( arguments.input, "ledgerId" ), "ledgerId", variables.ERROR );
		var ledger   = visibleLedger( arguments.firmId, arguments.user, ledgerId );

		if ( ledger.isEmpty() ) {
			throw( type = "Trust.NotFound", message = "No such ledger." );
		}

		var periodFrom = reader.readDate( reader.valueOf( arguments.input, "periodFrom" ), "periodFrom", variables.ERROR, true );
		var periodTo   = reader.readDate( reader.valueOf( arguments.input, "periodTo" ), "periodTo", variables.ERROR, true );
		var issuedOn   = readDateOrToday( arguments.input, "issuedOn" );

		if ( compare( periodTo, periodFrom ) < 0 ) {
			throw( type = variables.ERROR, message = "The end of the period cannot be before its start.", extendedInfo = "periodTo" );
		}

		if ( compare( periodTo, issuedOn ) > 0 ) {
			throw( type = variables.ERROR, message = "A statement cannot cover days after it was given.", extendedInfo = "periodTo" );
		}

		var sentTo = reader.readText( reader.valueOf( arguments.input, "sentToName" ), "sentToName", 255, variables.ERROR );
		var shown  = variables.ledgers.entries( arguments.firmId, ledger.id, periodFrom, periodTo );
		var opening = variables.ledgers.balanceBefore( arguments.firmId, ledger.id, periodFrom );

		return variables.statements.insert( arguments.firmId, {
			"ledgerId"        : ledger.id,
			"periodFrom"      : periodFrom,
			"periodTo"        : periodTo,
			"reason"          : reader.readChoice( reader.valueOf( arguments.input, "reason" ), variables.REASONS, "reason", variables.ERROR ),
			"issuedOn"        : issuedOn,
			"sentToName"      : len( sentTo ) ? sentTo : ledger.personName,
			"openingBalance"  : opening,
			"closingBalance"  : shown.isEmpty() ? opening : shown[ shown.len() ].balance,
			"entryCount"      : shown.len(),
			"createdByUserId" : val( arguments.user.id ),
			"createdByName"   : arguments.user.name
		} );
	}

	/* ----------------------------------------------------------- matter */

	/** A matter's trust ledgers and what they hold altogether. */
	struct function matterSummary( required numeric firmId, required struct user, required numeric matterId ){
		variables.walls.requireVisible( arguments.firmId, arguments.user, arguments.matterId );

		var found = variables.ledgers.search( arguments.firmId, val( arguments.user.id ), { "matterId" : arguments.matterId } );
		var held  = [];

		for ( var ledger in found ) {
			held.append( ledger.balance );
		}

		return { "matterId" : arguments.matterId, "ledgers" : found, "held" : variables.money.sum( held ) };
	}

	/* ----------------------------------------------------------- internals */

	private struct function requireAccount( required numeric firmId, required numeric id ){
		var found = getAccount( arguments.firmId, arguments.id );

		if ( found.isEmpty() ) {
			throw( type = "Trust.NotFound", message = "No such trust account." );
		}

		return found;
	}

	private struct function cleanAccount( required struct input, required boolean creating ){
		var data = {};

		if ( arguments.creating || structKeyExists( arguments.input, "accountName" ) ) {
			var name = reader.readText( reader.valueOf( arguments.input, "accountName" ), "accountName", 200, variables.ERROR, true );

			if ( !reFindNoCase( "law practice trust (account|a/c)", name ) ) {
				throw(
					type         = variables.ERROR,
					message      = "A general trust account's name includes the practice's name and ""law practice trust account"" or ""law practice trust a/c"".",
					extendedInfo = "accountName"
				);
			}

			data[ "accountName" ] = name;
		}

		if ( arguments.creating || structKeyExists( arguments.input, "institutionName" ) ) {
			data[ "institutionName" ] = reader.readText( reader.valueOf( arguments.input, "institutionName" ), "institutionName", 150, variables.ERROR, true );
		}

		if ( arguments.creating || structKeyExists( arguments.input, "note" ) ) {
			data[ "note" ] = reader.readText( reader.valueOf( arguments.input, "note" ), "note", 1000, variables.ERROR );
		}

		return data;
	}

	private string function readBsb( required any given ){
		var typed = isSimpleValue( arguments.given ) ? reReplace( trim( arguments.given ), "[\s-]", "", "all" ) : "";

		if ( !reFind( "^[0-9]{6}$", typed ) ) {
			throw( type = variables.ERROR, message = "A BSB is six digits, such as 062-000.", extendedInfo = "bsb" );
		}

		return left( typed, 3 ) & "-" & right( typed, 3 );
	}

	private string function readAccountNumber( required any given ){
		var typed = isSimpleValue( arguments.given ) ? reReplace( trim( arguments.given ), "[\s-]", "", "all" ) : "";

		if ( !reFind( "^[0-9]{4,12}$", typed ) ) {
			throw( type = variables.ERROR, message = "An account number is 4 to 12 digits.", extendedInfo = "accountNumber" );
		}

		return typed;
	}

	private string function readDateOrToday( required struct input, required string field ){
		var given = reader.readDate( reader.valueOf( arguments.input, arguments.field ), arguments.field, variables.ERROR );

		if ( !len( given ) ) {
			return variables.clock.today();
		}

		notFuture( given, arguments.field );

		return given;
	}

	private function notFuture( required string day, required string field ){
		if ( compare( arguments.day, variables.clock.today() ) > 0 ) {
			throw( type = variables.ERROR, message = "This date has not happened yet.", extendedInfo = arguments.field );
		}
	}

	private boolean function isClientOf( required numeric firmId, required numeric matterId, required numeric clientId ){
		for ( var link in variables.parts.clientsFor( arguments.firmId, arguments.matterId ) ) {
			if ( link.clientId == arguments.clientId ) {
				return true;
			}
		}

		return false;
	}

	private struct function ledgerFilters( required numeric firmId, required struct user, required struct input ){
		var filters   = {};
		var accountId = reader.readId( reader.valueOf( arguments.input, "trustAccountId" ), "trustAccountId", variables.ERROR );
		var matterId  = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );
		var status    = reader.valueOf( arguments.input, "status" );
		var asOf      = reader.readDate( reader.valueOf( arguments.input, "asOf" ), "asOf", variables.ERROR );
		var inDebit   = reader.valueOf( arguments.input, "inDebit" );
		var nonZero   = reader.valueOf( arguments.input, "nonZero" );

		if ( accountId > 0 ) {
			filters[ "trustAccountId" ] = accountId;
		}

		if ( matterId > 0 ) {
			variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );
			filters[ "matterId" ] = matterId;
		}

		if ( len( status ) ) {
			filters[ "status" ] = reader.readChoice( status, variables.STATUSES, "status", variables.ERROR );
		}

		if ( len( asOf ) ) {
			filters[ "asOf" ] = asOf;
		}

		if ( isBoolean( inDebit ) && inDebit ) {
			filters[ "inDebit" ] = true;
		}

		if ( isBoolean( nonZero ) && nonZero ) {
			filters[ "nonZero" ] = true;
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
