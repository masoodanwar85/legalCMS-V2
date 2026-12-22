/**
 * Invoices and credit notes (plan module C04), and a matter's billing summary.
 *
 * - **A draft reserves its charges.** Adding a time entry or disbursement to a
 *   draft allocates it, and the allocation is unique to the charge, so two
 *   drafts made at the same moment cannot both take it. Discarding a draft
 *   frees them.
 * - **Issuing is one step, done once.** It numbers the invoice, fixes its
 *   totals from its lines, and from then on nothing on it changes. A repeat
 *   of the same issue request (same `Idempotency-Key`) gets the first result.
 *   Its number is taken just before, so an issue that fails leaves a gap in
 *   the sequence rather than holding the sequence locked.
 * - **An issued invoice is reduced only by a credit note**, never edited or
 *   deleted, and never by more than it still owes.
 * - GST is worked out per line at the rate the draft was made with.
 *
 * What a bill to a client must contain under the Legal Profession Uniform
 * Law (for example a statement of the client's rights), and what a tax
 * invoice must show under GST law, have not been verified for this product
 * and are not added here.
 */
component singleton {

	property name="invoices"      inject="InvoiceRepository@billing";
	property name="lines"         inject="InvoiceLineRepository@billing";
	property name="timeLinks"     inject="TimeAllocationRepository@billing";
	property name="costLinks"     inject="DisbursementAllocationRepository@billing";
	property name="credits"       inject="CreditNoteRepository@billing";
	property name="allocations"   inject="PaymentAllocationRepository@billing";
	property name="emails"        inject="InvoiceEmailRepository@billing";
	property name="entries"       inject="TimeEntryRepository@billing";
	property name="disbursements" inject="DisbursementRepository@billing";
	property name="costs"         inject="CostsService@billing";
	property name="parts"         inject="MatterPartsRepository@matters";
	property name="walls"         inject="MatterAccessService@matters";
	property name="timeline"      inject="MatterEventRepository@matters";
	property name="setupService"  inject="SetupService@setup";
	property name="reader"        inject="ValueReader@clients";
	property name="money"         inject="Money@billing";
	property name="clock"         inject="Clock@billing";
	property name="settings"      inject="coldbox:moduleSettings:billing";

	variables.ERROR      = "Billing.InvalidInvoice";
	variables.STATE      = "Billing.InvalidState";
	variables.TAX_CODES  = [ "gst", "gst_free" ];
	variables.LINE_KINDS = [ "fee", "other" ];
	variables.STATUSES   = [ "draft", "issued" ];

	/* ----------------------------------------------------------- reads */

	numeric function count( required numeric firmId, required struct user, required struct input ){
		return variables.invoices.countSearch( arguments.firmId, val( arguments.user.id ), cleanFilters( arguments.input ) );
	}

	/** @input matterId, status, unpaid */
	array function list( required numeric firmId, required struct user, required struct input, numeric limit = 25, numeric offset = 0 ){
		return variables.invoices.search( arguments.firmId, val( arguments.user.id ), cleanFilters( arguments.input ), arguments.limit, arguments.offset );
	}

	/** What is owed on the issued invoices the user may see, and how much of it is past due. */
	struct function unpaidTotals( required numeric firmId, required struct user ){
		var today = variables.clock.today();
		var found = variables.invoices.unpaidTotals( arguments.firmId, val( arguments.user.id ), today );

		found[ "today" ] = today;

		return found;
	}

	/** The invoice with its lines, credit notes, payments and emails, or {} when it is not there or not visible. */
	struct function get( required numeric firmId, required struct user, required numeric id ){
		var found = arguments.id > 0 ? variables.invoices.findDetailed( arguments.firmId, arguments.id ) : {};

		if ( found.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, found.matterId ) ) {
			return {};
		}

		found[ "lines" ]       = variables.lines.forInvoice( arguments.firmId, found.id );
		found[ "creditNotes" ] = variables.credits.forInvoice( arguments.firmId, found.id );
		found[ "payments" ]    = variables.allocations.forInvoice( arguments.firmId, found.id );
		found[ "emails" ]      = variables.emails.forInvoice( arguments.firmId, found.id );

		// The issue key is how a repeat is recognised; it is not shown.
		found.delete( "issueKey" );

		return found;
	}

	/**
	 * A matter's money at a glance: its estimate and how much of it is used,
	 * the agreement and charging rule in force, unbilled work, and what has
	 * been billed, paid, credited and is still owed.
	 */
	struct function summary( required numeric firmId, required struct user, required numeric matterId ){
		variables.walls.requireVisible( arguments.firmId, arguments.user, arguments.matterId );

		var today       = variables.clock.today();
		var estimate    = variables.costs.latestEstimate( arguments.firmId, arguments.matterId );
		var time        = variables.entries.unbilledTotals( arguments.firmId, arguments.matterId );
		var outlays     = variables.disbursements.unbilledTotals( arguments.firmId, arguments.matterId );
		var totals      = variables.invoices.matterTotals( arguments.firmId, arguments.matterId );
		var timeValue   = variables.money.add( time.total, 0 );
		var outlayValue = variables.money.add( outlays.exGst, 0 );
		var toDate      = variables.money.sum( [ totals.billedExGst, timeValue, outlayValue ] );
		var result      = {
			"matterId"                 : arguments.matterId,
			"estimate"                 : estimate,
			"agreement"                : variables.costs.currentAgreement( arguments.firmId, arguments.matterId ),
			"chargingRule"             : variables.costs.ruleOn( arguments.firmId, arguments.matterId, today ),
			"unbilledTimeCount"        : time.count,
			"unbilledTime"             : timeValue,
			"unbilledDisbursementCount": outlays.count,
			"unbilledDisbursements"    : outlayValue,
			"billed"                   : totals.billed,
			"paid"                     : totals.paid,
			"credited"                 : totals.credited,
			"outstanding"              : variables.money.subtract( variables.money.subtract( totals.billed, totals.paid ), totals.credited ),
			"costsToDateExGst"         : toDate,
			"overEstimate"             : false,
			"estimateUsedPercent"      : ""
		};

		// Billed (before GST) plus unbilled work, against the latest estimate.
		if ( !estimate.isEmpty() && !variables.money.isZero( estimate.amountExGst ) ) {
			result[ "overEstimate" ]        = variables.money.compareAmounts( toDate, estimate.amountExGst ) > 0;
			result[ "estimateUsedPercent" ] = javacast( "int", round( val( toDate ) * 100 / val( estimate.amountExGst ) ) );
		}

		return result;
	}

	/* ----------------------------------------------------------- drafts */

	/**
	 * A draft invoice for a matter.
	 *
	 * @input matterId, and optionally billToClientId (the matter's primary
	 *        client), dueOn, notes, and what to bill: includeUnbilled (all the
	 *        matter's unbilled time and firm-paid disbursements), or the chosen
	 *        timeEntryIds and disbursementIds. If one of those cannot be
	 *        billed, no draft is made.
	 */
	struct function create( required numeric firmId, required struct user, required struct input ){
		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );

		if ( matterId == 0 ) {
			throw( type = variables.ERROR, message = "This field is required.", extendedInfo = "matterId" );
		}

		variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );

		var billTo = readBillTo( arguments.firmId, matterId, reader.valueOf( arguments.input, "billToClientId" ) );
		var data   = {
			"matterId"        : matterId,
			"status"          : "draft",
			"billToClientId"  : billTo.clientId,
			"billToName"      : billTo.name,
			"gstRate"         : variables.money.add( variables.settings.gstRatePercent, 0 ),
			"dueOn"           : reader.readDate( reader.valueOf( arguments.input, "dueOn" ), "dueOn", variables.ERROR ),
			"notes"           : reader.readText( reader.valueOf( arguments.input, "notes" ), "notes", 2000, variables.ERROR ),
			"createdByUserId" : val( arguments.user.id ),
			"createdByName"   : arguments.user.name
		};
		var include = reader.valueOf( arguments.input, "includeUnbilled", false );
		var chosen  = readCharges( arguments.input );
		var made    = {};

		transaction {
			made = variables.invoices.insert( arguments.firmId, data );

			if ( isBoolean( include ) && include ) {
				chosen = {
					"timeIds"   : variables.entries.unbilledIds( arguments.firmId, matterId ),
					"outlayIds" : variables.disbursements.unbilledIds( arguments.firmId, matterId )
				};
			}

			billAll( arguments.firmId, made, chosen );
		}

		return get( arguments.firmId, arguments.user, made.id );
	}

	/** A draft only. @input dueOn?, notes?, billToClientId? */
	struct function update(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = requireDraft( arguments.firmId, arguments.user, arguments.id );
		var data    = {};

		if ( structKeyExists( arguments.input, "dueOn" ) ) {
			data[ "dueOn" ] = reader.readDate( arguments.input.dueOn, "dueOn", variables.ERROR );
		}

		if ( structKeyExists( arguments.input, "notes" ) ) {
			data[ "notes" ] = reader.readText( arguments.input.notes, "notes", 2000, variables.ERROR );
		}

		if ( structKeyExists( arguments.input, "billToClientId" ) ) {
			var billTo = readBillTo( arguments.firmId, current.matterId, arguments.input.billToClientId );

			data[ "billToClientId" ] = billTo.clientId;
			data[ "billToName" ]     = billTo.name;
		}

		variables.invoices.updateInFirm( arguments.firmId, current.id, arguments.version, data );

		return get( arguments.firmId, arguments.user, current.id );
	}

	/** Throw a draft away, freeing its charges. An issued invoice is never deleted. */
	function discard( required numeric firmId, required struct user, required numeric id ){
		var current = requireDraft( arguments.firmId, arguments.user, arguments.id );

		transaction {
			if ( !variables.invoices.lockRow( arguments.firmId, current.id ) || variables.invoices.findInFirm( arguments.firmId, current.id ).status != "draft" ) {
				throw( type = variables.STATE, message = "Only a draft invoice can be discarded." );
			}

			variables.invoices.deleteInFirm( arguments.firmId, current.id );
		}

		return this;
	}

	/**
	 * Put unbilled charges of the matter on a draft.
	 *
	 * @input timeEntryIds (hourly, unbilled), disbursementIds (firm-paid, unbilled): either or both
	 */
	struct function charge( required numeric firmId, required struct user, required numeric id, required struct input ){
		var chosen = readCharges( arguments.input );

		if ( chosen.timeIds.isEmpty() && chosen.outlayIds.isEmpty() ) {
			throw( type = variables.ERROR, message = "Choose time entries or disbursements to add.", extendedInfo = "timeEntryIds" );
		}

		var current = requireDraft( arguments.firmId, arguments.user, arguments.id );

		transaction {
			var locked = lockDraft( arguments.firmId, current.id );

			billAll( arguments.firmId, locked, chosen );
			touch( arguments.firmId, locked );
		}

		return get( arguments.firmId, arguments.user, current.id );
	}

	/**
	 * A line that is not a time entry or disbursement: a fixed fee, say.
	 *
	 * @input description, amountExGst, kind? (fee), taxCode? (gst)
	 */
	struct function addLine( required numeric firmId, required struct user, required numeric id, required struct input ){
		var current = requireDraft( arguments.firmId, arguments.user, arguments.id );
		var amount  = variables.money.read( reader.valueOf( arguments.input, "amountExGst" ), "amountExGst", variables.ERROR );
		var taxCode = reader.readChoice( reader.valueOf( arguments.input, "taxCode", "gst" ), variables.TAX_CODES, "taxCode", variables.ERROR );
		var line    = {
			"kind"        : reader.readChoice( reader.valueOf( arguments.input, "kind", "fee" ), variables.LINE_KINDS, "kind", variables.ERROR ),
			"description" : reader.readText( reader.valueOf( arguments.input, "description" ), "description", 2000, variables.ERROR, true ),
			"amountExGst" : amount,
			"taxCode"     : taxCode,
			"gstAmount"   : taxCode == "gst" ? variables.money.gstOn( amount, current.gstRate ) : "0.00"
		};

		transaction {
			var locked = lockDraft( arguments.firmId, current.id );

			line[ "invoiceId" ] = locked.id;
			variables.lines.insert( arguments.firmId, line );
			touch( arguments.firmId, locked );
		}

		return get( arguments.firmId, arguments.user, current.id );
	}

	/** @input lineId. Removing a time or disbursement line frees that charge. */
	struct function removeLine( required numeric firmId, required struct user, required numeric id, required struct input ){
		var current = requireDraft( arguments.firmId, arguments.user, arguments.id );
		var lineId  = reader.readId( reader.valueOf( arguments.input, "lineId" ), "lineId", variables.ERROR );
		var line    = lineId > 0 ? variables.lines.findInFirm( arguments.firmId, lineId ) : {};

		if ( line.isEmpty() || line.invoiceId != current.id ) {
			throw( type = variables.ERROR, message = "Choose a line of this invoice.", extendedInfo = "lineId" );
		}

		transaction {
			var locked = lockDraft( arguments.firmId, current.id );

			variables.lines.deleteInFirm( arguments.firmId, line.id );
			touch( arguments.firmId, locked );
		}

		return get( arguments.firmId, arguments.user, current.id );
	}

	/* ----------------------------------------------------------- issue and credit */

	/**
	 * Issue a draft: number it, fix its totals, and make it final.
	 *
	 * @version  The version the issuer reviewed: an invoice changed since is refused as stale.
	 * @issueKey The request's Idempotency-Key (required, at most 100 characters).
	 * @input    dueOn? (otherwise the draft's, else the firm's payment terms)
	 * @audit    Writes the change log inside the transaction; see `ApiHandler.auditor()`.
	 * @return   `{ invoice, repeated }`: repeated is true when this key had already issued it.
	 */
	struct function issue(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required string issueKey,
		required struct input,
		required any audit
	){
		var current = get( arguments.firmId, arguments.user, arguments.id );

		if ( current.isEmpty() ) {
			throw( type = "Billing.NotFound", message = "No such invoice." );
		}

		var key = trim( arguments.issueKey );

		if ( !len( key ) ) {
			throw( type = variables.ERROR, message = "Send an Idempotency-Key header, so a repeated request cannot issue twice.", extendedInfo = "idempotencyKey" );
		}

		if ( len( key ) > 100 ) {
			throw( type = variables.ERROR, message = "An Idempotency-Key is at most 100 characters.", extendedInfo = "idempotencyKey" );
		}

		if ( current.status == "issued" ) {
			return repeatOrRefuse( arguments.firmId, arguments.user, current.id, key );
		}

		// Refused before a number is taken, so a stale request leaves no gap.
		if ( current.version != arguments.version ) {
			throw( type = "Persistence.Stale", message = "This invoice has changed since you opened it. Reload it and try again." );
		}

		if ( current.lines.isEmpty() ) {
			throw( type = variables.STATE, message = "There is nothing on this invoice to issue." );
		}

		var today = variables.clock.today();
		var dueOn = reader.readDate( reader.valueOf( arguments.input, "dueOn", current.dueOn ), "dueOn", variables.ERROR );

		if ( !len( dueOn ) ) {
			dueOn = variables.clock.addDays( today, variables.settings.paymentTermsDays );
		}

		if ( compare( dueOn, today ) < 0 ) {
			throw( type = variables.ERROR, message = "The due date cannot be before the issue date.", extendedInfo = "dueOn" );
		}

		if ( variables.money.isZero( current.total ) ) {
			throw( type = variables.STATE, message = "This invoice comes to nothing, so there is nothing to issue." );
		}

		var number = variables.setupService.nextNumber( arguments.firmId, "invoice" );
		var issued = {};

		transaction {
			var locked = variables.invoices.lockRow( arguments.firmId, current.id ) ? variables.invoices.findInFirm( arguments.firmId, current.id ) : {};

			if ( locked.isEmpty() ) {
				throw( type = "Billing.NotFound", message = "No such invoice." );
			}

			if ( locked.status == "issued" ) {
				// Lost the race to an issue a moment earlier.
				return repeatOrRefuse( arguments.firmId, arguments.user, current.id, key );
			}

			var exGst = [];
			var gst   = [];

			for ( var line in variables.lines.forInvoice( arguments.firmId, current.id ) ) {
				exGst.append( line.amountExGst );
				gst.append( line.gstAmount );
			}

			var subtotal = variables.money.sum( exGst );
			var gstTotal = variables.money.sum( gst );
			var total    = variables.money.add( subtotal, gstTotal );

			if ( variables.money.isZero( total ) ) {
				throw( type = variables.STATE, message = "This invoice comes to nothing, so there is nothing to issue." );
			}

			variables.invoices.updateInFirm( arguments.firmId, current.id, arguments.version, {
				"status"         : "issued",
				"invoiceNumber"  : number,
				"issuedOn"       : today,
				"dueOn"          : dueOn,
				"subtotalExGst"  : subtotal,
				"gstTotal"       : gstTotal,
				"total"          : total,
				"issueKey"       : key,
				"issuedByUserId" : val( arguments.user.id ),
				"issuedByName"   : arguments.user.name
			} );
			note( arguments.firmId, arguments.user, current.matterId, "Invoice #number# issued for $#total# including GST" );

			issued = get( arguments.firmId, arguments.user, current.id );
			arguments.audit( "update", "invoice", current.id, current, issued );
		}

		return { "invoice" : issued, "repeated" : false };
	}

	/**
	 * Credit part or all of what an issued invoice still owes.
	 *
	 * @input amount (including GST), reason
	 * @audit As for `issue()`.
	 */
	struct function credit( required numeric firmId, required struct user, required numeric id, required struct input, required any audit ){
		var current = get( arguments.firmId, arguments.user, arguments.id );

		if ( current.isEmpty() ) {
			throw( type = "Billing.NotFound", message = "No such invoice." );
		}

		if ( current.status != "issued" ) {
			throw( type = variables.STATE, message = "Only an issued invoice can be credited. Change the draft instead." );
		}

		var amount = variables.money.read( reader.valueOf( arguments.input, "amount" ), "amount", variables.ERROR );
		var reason = reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 1000, variables.ERROR, true );

		if ( variables.money.compareAmounts( amount, current.outstanding ) > 0 ) {
			throw( type = variables.ERROR, message = "A credit cannot be more than the $#current.outstanding# still owed.", extendedInfo = "amount" );
		}

		var number   = variables.setupService.nextNumber( arguments.firmId, "credit_note" );
		var credited = {};

		transaction {
			variables.invoices.lockRow( arguments.firmId, current.id );

			// Again under the lock: a payment or credit may have landed since.
			var before = get( arguments.firmId, arguments.user, current.id );
			var owed   = before.outstanding;

			if ( variables.money.compareAmounts( amount, owed ) > 0 ) {
				throw( type = variables.ERROR, message = "A credit cannot be more than the $#owed# still owed.", extendedInfo = "amount" );
			}

			var gst = variables.money.proportion( current.gstTotal, amount, current.total );

			variables.credits.insert( arguments.firmId, {
				"invoiceId"       : current.id,
				"creditNumber"    : number,
				"issuedOn"        : variables.clock.today(),
				"amountExGst"     : variables.money.subtract( amount, gst ),
				"gstAmount"       : gst,
				"total"           : amount,
				"reason"          : reason,
				"createdByUserId" : val( arguments.user.id ),
				"createdByName"   : arguments.user.name
			} );
			note( arguments.firmId, arguments.user, current.matterId, "Credit note #number# for $#amount# against invoice #current.invoiceNumber#" );

			credited = get( arguments.firmId, arguments.user, current.id );
			arguments.audit( "update", "invoice", current.id, before, credited );
		}

		return credited;
	}

	/* ----------------------------------------------------------- internals */

	/** The charges asked for: `{ timeIds, outlayIds }`, each empty when not given. */
	private struct function readCharges( required struct input ){
		return {
			"timeIds"   : structKeyExists( arguments.input, "timeEntryIds" ) ? readIds( arguments.input, "timeEntryIds" ) : [],
			"outlayIds" : structKeyExists( arguments.input, "disbursementIds" ) ? readIds( arguments.input, "disbursementIds" ) : []
		};
	}

	/** Put charges on a draft. Call inside a `transaction`. */
	private function billAll( required numeric firmId, required struct invoice, required struct charges ){
		for ( var entryId in arguments.charges.timeIds ) {
			billTime( arguments.firmId, arguments.invoice, entryId );
		}

		for ( var outlayId in arguments.charges.outlayIds ) {
			billDisbursement( arguments.firmId, arguments.invoice, outlayId );
		}
	}

	/** Put one time entry on a draft. Call inside a `transaction`. */
	private function billTime( required numeric firmId, required struct invoice, required numeric entryId ){
		variables.entries.lockRow( arguments.firmId, arguments.entryId );

		var entry = variables.entries.findDetailed( arguments.firmId, arguments.entryId );

		if ( entry.isEmpty() || entry.matterId != arguments.invoice.matterId ) {
			throw( type = variables.ERROR, message = "Choose time entries of this invoice's matter.", extendedInfo = "timeEntryIds" );
		}

		if ( entry.status != "open" ) {
			throw( type = variables.ERROR, message = "A written-off time entry cannot be billed.", extendedInfo = "timeEntryIds" );
		}

		if ( entry.chargeBasis != "hourly" ) {
			throw(
				type         = variables.ERROR,
				message      = entry.chargeBasis == "fixed_fee"
					? "This time is covered by the matter's fixed fee. Bill the fee as a line instead."
					: "This time was recorded as not chargeable.",
				extendedInfo = "timeEntryIds"
			);
		}

		if ( len( entry.invoiceId ) ) {
			throw( type = "Billing.ChargeTaken", message = "A time entry is already on another invoice." );
		}

		// Moves the entry's version under the lock, so a write-off, adjustment
		// or edit made from a screen read before this is refused as stale.
		variables.entries.updateInFirm( arguments.firmId, entry.id, entry.version, {} );

		var line = variables.lines.insert( arguments.firmId, {
			"invoiceId"   : arguments.invoice.id,
			"kind"        : "time",
			"description" : "#entry.staffName#: #entry.description#",
			"workDate"    : entry.workDate,
			"minutes"     : entry.chargeableMinutes,
			"amountExGst" : entry.billableAmount,
			"taxCode"     : "gst",
			"gstAmount"   : variables.money.gstOn( entry.billableAmount, arguments.invoice.gstRate )
		} );

		claim( variables.timeLinks, arguments.firmId, {
			"invoiceId"     : arguments.invoice.id,
			"invoiceLineId" : line.id,
			"timeEntryId"   : entry.id,
			"amount"        : entry.billableAmount
		} );
	}

	/** Put one disbursement on a draft. Call inside a `transaction`. */
	private function billDisbursement( required numeric firmId, required struct invoice, required numeric disbursementId ){
		variables.disbursements.lockRow( arguments.firmId, arguments.disbursementId );

		var outlay = variables.disbursements.findDetailed( arguments.firmId, arguments.disbursementId );

		if ( outlay.isEmpty() || outlay.matterId != arguments.invoice.matterId ) {
			throw( type = variables.ERROR, message = "Choose disbursements of this invoice's matter.", extendedInfo = "disbursementIds" );
		}

		if ( outlay.paidFrom != "firm" ) {
			throw(
				type         = variables.ERROR,
				message      = outlay.paidFrom == "trust"
					? "This disbursement was paid from the trust account with the client's money, so it is not billed again."
					: "The client paid this disbursement directly, so it is not billed.",
				extendedInfo = "disbursementIds"
			);
		}

		if ( outlay.status != "open" ) {
			throw( type = variables.ERROR, message = "A written-off disbursement cannot be billed.", extendedInfo = "disbursementIds" );
		}

		if ( len( outlay.invoiceId ) ) {
			throw( type = "Billing.ChargeTaken", message = "A disbursement is already on another invoice." );
		}

		// As for time: a change read before this is refused as stale.
		variables.disbursements.updateInFirm( arguments.firmId, outlay.id, outlay.version, {} );

		var line = variables.lines.insert( arguments.firmId, {
			"invoiceId"   : arguments.invoice.id,
			"kind"        : "disbursement",
			"description" : outlay.description,
			"workDate"    : outlay.incurredOn,
			"amountExGst" : outlay.amountExGst,
			"taxCode"     : outlay.taxCode,
			"gstAmount"   : outlay.gstAmount
		} );

		claim( variables.costLinks, arguments.firmId, {
			"invoiceId"      : arguments.invoice.id,
			"invoiceLineId"  : line.id,
			"disbursementId" : outlay.id,
			"amount"         : variables.money.add( outlay.amountExGst, outlay.gstAmount )
		} );
	}

	/**
	 * Record the allocation. Its unique key is the last word: if another
	 * invoice took the charge between our check and this insert, it fails.
	 */
	private function claim( required any repository, required numeric firmId, required struct data ){
		try {
			arguments.repository.insert( arguments.firmId, arguments.data );
		} catch ( any e ) {
			if ( ( e.type ?: "" ) == "Records.AlreadyExists" ) {
				throw( type = "Billing.ChargeTaken", message = "That charge is already on another invoice." );
			}

			rethrow;
		}
	}

	private struct function repeatOrRefuse( required numeric firmId, required struct user, required numeric id, required string issueKey ){
		var stored = variables.invoices.findInFirm( arguments.firmId, arguments.id );

		if ( len( arguments.issueKey ) && compare( stored.issueKey, arguments.issueKey ) == 0 ) {
			return { "invoice" : get( arguments.firmId, arguments.user, arguments.id ), "repeated" : true };
		}

		throw( type = "Billing.AlreadyExists", message = "This invoice has already been issued as #stored.invoiceNumber#." );
	}

	private struct function requireDraft( required numeric firmId, required struct user, required numeric id ){
		var current = get( arguments.firmId, arguments.user, arguments.id );

		if ( current.isEmpty() ) {
			throw( type = "Billing.NotFound", message = "No such invoice." );
		}

		if ( current.status != "draft" ) {
			throw( type = variables.STATE, message = "This invoice has been issued and cannot change. Credit it instead." );
		}

		return current;
	}

	/** Lock a draft for a change and check it is still a draft. Call inside a `transaction`. */
	private struct function lockDraft( required numeric firmId, required numeric id ){
		var locked = variables.invoices.lockRow( arguments.firmId, arguments.id ) ? variables.invoices.findInFirm( arguments.firmId, arguments.id ) : {};

		if ( locked.isEmpty() || locked.status != "draft" ) {
			throw( type = variables.STATE, message = "This invoice has been issued and cannot change. Credit it instead." );
		}

		return locked;
	}

	/**
	 * Move a draft's version when its lines change, so whoever issues it has
	 * to have seen the lines as they are.
	 */
	private function touch( required numeric firmId, required struct invoice ){
		variables.invoices.updateInFirm( arguments.firmId, arguments.invoice.id, arguments.invoice.version, {} );
	}

	/** One of the matter's clients: `{ clientId, name }`. Empty: the primary client. */
	private struct function readBillTo( required numeric firmId, required numeric matterId, required any given ){
		var clientId = reader.readId( arguments.given, "billToClientId", variables.ERROR );
		var clients  = variables.parts.clientsFor( arguments.firmId, arguments.matterId );

		for ( var party in clients ) {
			if ( ( clientId == 0 && party.isPrimary ) || party.clientId == clientId ) {
				return { "clientId" : party.clientId, "name" : party.name };
			}
		}

		if ( clientId > 0 ) {
			throw( type = variables.ERROR, message = "Choose one of this matter's clients.", extendedInfo = "billToClientId" );
		}

		return { "clientId" : 0, "name" : "" };
	}

	private array function readIds( required struct input, required string field ){
		var given = reader.valueOf( arguments.input, arguments.field, [] );

		if ( isSimpleValue( given ) ) {
			given = listToArray( given );
		}

		if ( !isArray( given ) || given.isEmpty() || given.len() > 500 ) {
			throw( type = variables.ERROR, message = "Choose at least one, and no more than 500.", extendedInfo = arguments.field );
		}

		var ids = [];

		for ( var item in given ) {
			var id = reader.readId( item, arguments.field, variables.ERROR );

			if ( id > 0 && !ids.find( id ) ) {
				ids.append( id );
			}
		}

		if ( ids.isEmpty() ) {
			throw( type = variables.ERROR, message = "Choose at least one.", extendedInfo = arguments.field );
		}

		return ids;
	}

	private struct function cleanFilters( required struct input ){
		var filters  = {};
		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );
		var status   = reader.valueOf( arguments.input, "status" );
		var unpaid   = reader.valueOf( arguments.input, "unpaid" );

		if ( matterId > 0 ) {
			filters[ "matterId" ] = matterId;
		}

		if ( len( status ) ) {
			filters[ "status" ] = reader.readChoice( status, variables.STATUSES, "status", variables.ERROR );
		}

		if ( isBoolean( unpaid ) && unpaid ) {
			filters[ "unpaid" ] = true;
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
