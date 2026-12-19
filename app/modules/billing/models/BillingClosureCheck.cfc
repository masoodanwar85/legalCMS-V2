/** Unbilled work and unsettled invoices, for closing a matter. See ClosureCheckRegistry@matters. */
component singleton {

	property name="entries"       inject="TimeEntryRepository@billing";
	property name="disbursements" inject="DisbursementRepository@billing";
	property name="timers"        inject="TimerRepository@billing";
	property name="invoices"      inject="InvoiceRepository@billing";
	property name="rules"         inject="ChargingRuleRepository@billing";
	property name="money"         inject="Money@billing";

	array function check( required numeric firmId, required numeric matterId ){
		var time    = variables.entries.unbilledTotals( arguments.firmId, arguments.matterId );
		var outlays = variables.disbursements.unbilledTotals( arguments.firmId, arguments.matterId );
		var running = variables.timers
			.listForFirm( arguments.firmId, 0, 0, { "matter_id" : arguments.matterId } )
			.filter( ( t ) => !len( t.stoppedAt ) )
			.map( ( t ) => t.id );
		var drafts = variables.invoices
			.listForFirm( arguments.firmId, 0, 0, { "matter_id" : arguments.matterId, "status" : "draft" } )
			.map( ( i ) => i.id );
		var totals      = variables.invoices.matterTotals( arguments.firmId, arguments.matterId );
		var outstanding = variables.money.subtract( variables.money.subtract( totals.billed, totals.paid ), totals.credited );
		var unbilled    = time.count + outlays.count + running.len() + drafts.len();
		// A fixed fee is a line someone adds to an invoice, so the system cannot tell whether it was billed.
		var fixedFee    = !variables.rules.forMatter( arguments.firmId, arguments.matterId ).filter( ( r ) => r.basis == "fixed_fee" ).isEmpty();
		var settled     = variables.money.isZero( outstanding );

		return [
			{
				"key"    : "unbilled_work",
				"label"  : "Unbilled work",
				"result" : unbilled > 0 ? "attention" : ( fixedFee ? "confirm" : "clear" ),
				"detail" : unbilled > 0
					? "Unbilled time entries: #time.count#. Unbilled disbursements: #outlays.count#. Running timers: #running.len()#. Draft invoices: #drafts.len()#."
						& ( fixedFee ? " Say too whether the fixed fee has been billed." : "" )
					: ( fixedFee ? "Nothing recorded is left to bill. Say whether the fixed fee has been billed." : "Nothing left to bill." ),
				"state"  : hash(
					serializeJSON( [
						time.total,
						variables.entries.unbilledIds( arguments.firmId, arguments.matterId ),
						outlays.exGst,
						variables.disbursements.unbilledIds( arguments.firmId, arguments.matterId ),
						running,
						drafts
					] )
				)
			},
			{
				"key"    : "invoices",
				"label"  : "Unpaid invoices",
				"result" : settled ? "clear" : "attention",
				"detail" : settled
					? "Every issued invoice is settled."
					: "Issued invoices are not all settled. A matter may close with money owing, and paying it later does not reopen the matter.",
				// Not the balance alone: one invoice paid and another issued could leave it the same.
				"state"  : "#totals.billed#|#totals.paid#|#totals.credited#"
			}
		];
	}

}
