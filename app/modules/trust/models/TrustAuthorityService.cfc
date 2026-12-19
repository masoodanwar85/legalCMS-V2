/**
 * Written authorities to withdraw trust money (plan module C05).
 *
 * Every payment out of a ledger, and every transfer from one, names the
 * authority it relies on. An authority records its basis, who gave it and
 * when, the date from which it may be used, how much it covers, and
 * optionally the only payee it allows.
 *
 * The bases follow the cases in Uniform General Rules r 42 as we read them;
 * we do not decide whether a basis is met:
 *
 *   costs_bill         legal costs on a bill given, once the client's time to
 *                      object has passed (r 42(3)): set `effectiveOn` to the
 *                      first day withdrawal is allowed; we do not work out
 *                      business days
 *   costs_instruction  legal costs under the client's written instructions (r 42(4))
 *   client_direction   payment to a third party on the person's written direction
 *   reimbursement      reimbursing money the practice paid out for the client (r 42(5))
 *   other_written      any other written authority, described
 *
 * An authority is never edited. One given in error, or withdrawn by the
 * client, is revoked with a reason; payments already made stay.
 */
component singleton {

	property name="authorities"    inject="TrustAuthorityRepository@trust";
	property name="accountService" inject="TrustAccountService@trust";
	property name="invoices"       inject="InvoiceRepository@billing";
	property name="documents"      inject="DocumentRepository@documents";
	property name="reader"         inject="ValueReader@clients";
	property name="money"          inject="Money@billing";
	property name="clock"          inject="Clock@billing";

	variables.ERROR  = "Trust.InvalidInput";
	variables.STATE  = "Trust.InvalidState";
	variables.BASES  = [ "costs_bill", "costs_instruction", "client_direction", "reimbursement", "other_written" ];

	array function forLedger( required numeric firmId, required struct user, required numeric ledgerId ){
		var ledger = variables.accountService.visibleLedger( arguments.firmId, arguments.user, arguments.ledgerId );

		if ( ledger.isEmpty() ) {
			throw( type = "Trust.NotFound", message = "No such ledger." );
		}

		return variables.authorities.forLedger( arguments.firmId, ledger.id );
	}

	/** {} when missing or on a ledger behind a wall. */
	struct function get( required numeric firmId, required struct user, required numeric id ){
		var found = arguments.id > 0 ? variables.authorities.findDetailed( arguments.firmId, arguments.id ) : {};

		if ( found.isEmpty() || variables.accountService.visibleLedger( arguments.firmId, arguments.user, found.ledgerId ).isEmpty() ) {
			return {};
		}

		return found;
	}

	/**
	 * @input ledgerId, basis, givenByName, givenOn, amountLimit, description,
	 *        and optionally effectiveOn (givenOn), payeeName, invoiceId (an
	 *        issued invoice of the ledger's matter; required for costs_bill),
	 *        documentId (the written authority, a document of the matter)
	 */
	struct function create( required numeric firmId, required struct user, required struct input ){
		var ledgerId = reader.readId( reader.valueOf( arguments.input, "ledgerId" ), "ledgerId", variables.ERROR );
		var ledger   = variables.accountService.visibleLedger( arguments.firmId, arguments.user, ledgerId );

		if ( ledgerId == 0 || ledger.isEmpty() ) {
			throw( type = variables.ERROR, message = "Choose a trust ledger of this firm.", extendedInfo = "ledgerId" );
		}

		var basis   = reader.readChoice( reader.valueOf( arguments.input, "basis" ), variables.BASES, "basis", variables.ERROR );
		var givenOn = reader.readDate( reader.valueOf( arguments.input, "givenOn" ), "givenOn", variables.ERROR, true );
		var effective = reader.readDate( reader.valueOf( arguments.input, "effectiveOn" ), "effectiveOn", variables.ERROR );

		if ( compare( givenOn, variables.clock.today() ) > 0 ) {
			throw( type = variables.ERROR, message = "An authority cannot be given on a day that has not happened.", extendedInfo = "givenOn" );
		}

		if ( !len( effective ) ) {
			effective = givenOn;
		}

		if ( compare( effective, givenOn ) < 0 ) {
			throw( type = variables.ERROR, message = "An authority cannot take effect before it was given.", extendedInfo = "effectiveOn" );
		}

		var invoiceId  = reader.readId( reader.valueOf( arguments.input, "invoiceId" ), "invoiceId", variables.ERROR );
		var documentId = reader.readId( reader.valueOf( arguments.input, "documentId" ), "documentId", variables.ERROR );

		if ( basis == "costs_bill" && invoiceId == 0 ) {
			throw( type = variables.ERROR, message = "Name the bill this withdrawal for legal costs relies on.", extendedInfo = "invoiceId" );
		}

		if ( invoiceId > 0 ) {
			var invoice = variables.invoices.findInFirm( arguments.firmId, invoiceId );

			if ( invoice.isEmpty() || invoice.matterId != ledger.matterId || invoice.status != "issued" ) {
				throw( type = variables.ERROR, message = "Choose an issued invoice of this ledger's matter.", extendedInfo = "invoiceId" );
			}

			// An authority that relies on a bill comes after the bill.
			if ( basis == "costs_bill" && compare( givenOn, invoice.issuedOn ) < 0 ) {
				throw( type = variables.ERROR, message = "This bill was given on #invoice.issuedOn#. The authority cannot be dated before it.", extendedInfo = "givenOn" );
			}
		}

		if ( documentId > 0 ) {
			var document = variables.documents.findInFirm( arguments.firmId, documentId );

			if ( document.isEmpty() || document.matterId != ledger.matterId ) {
				throw( type = variables.ERROR, message = "Choose a document of this ledger's matter.", extendedInfo = "documentId" );
			}
		}

		var made = variables.authorities.insert( arguments.firmId, {
			"ledgerId"        : ledger.id,
			"basis"           : basis,
			"invoiceId"       : invoiceId,
			"documentId"      : documentId,
			"givenByName"     : reader.readText( reader.valueOf( arguments.input, "givenByName" ), "givenByName", 255, variables.ERROR, true ),
			"givenOn"         : givenOn,
			"effectiveOn"     : effective,
			"amountLimit"     : variables.money.read( reader.valueOf( arguments.input, "amountLimit" ), "amountLimit", variables.ERROR ),
			"payeeName"       : reader.readText( reader.valueOf( arguments.input, "payeeName" ), "payeeName", 255, variables.ERROR ),
			"description"     : reader.readText( reader.valueOf( arguments.input, "description" ), "description", 1000, variables.ERROR, true ),
			"status"          : "active",
			"createdByUserId" : val( arguments.user.id ),
			"createdByName"   : arguments.user.name
		} );

		return variables.authorities.findDetailed( arguments.firmId, made.id );
	}

	/** @input reason */
	struct function revoke( required numeric firmId, required struct user, required numeric id, required numeric version, required struct input ){
		var current = get( arguments.firmId, arguments.user, arguments.id );

		if ( current.isEmpty() ) {
			throw( type = "Trust.NotFound", message = "No such authority." );
		}

		if ( current.status != "active" ) {
			throw( type = variables.STATE, message = "This authority has already been revoked." );
		}

		variables.authorities.updateInFirm( arguments.firmId, current.id, arguments.version, {
			"status"        : "revoked",
			"revokedAt"     : now(),
			"revokedReason" : reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 500, variables.ERROR, true )
		} );

		return variables.authorities.findDetailed( arguments.firmId, current.id );
	}

}
