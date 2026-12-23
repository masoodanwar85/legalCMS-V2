<cfscript>
// Rates, costs, time, disbursements, invoices and payments. Included by DemoData.cfm.

// What the firm prints on its invoices. Left alone if somebody has already saved their own.
// No ABN: a made-up one that passes the check could belong to a real business.
if ( !has( "invoicesettings" ) ) {
	settings = api( "owner", "GET", "invoice-settings" );
	if ( settings.version == 0 ) {
		api( "owner", "PATCH", "invoice-settings", {
			"version"        : 0,
			"legalName"      : "Demo Law Firm (sample)",
			"heading"        : "Sample invoice",
			"paymentDetails" : "SAMPLE ONLY. DO NOT PAY." & chr( 10 ) & "Account name: Demo Law Firm Sample Account" & chr( 10 ) & "BSB: 000-000" & chr( 10 ) & "Account number: 000000000" & chr( 10 ) & "Quote your invoice number.",
			"closingText"    : "Sample text. Replace this with your own closing wording, checked by a lawyer."
		}, "invoicesettings" );
	}
	note( "invoicesettings", 0 );
}

// matter, basis, rate or fee
for ( row in [ [ "rossi", "hourly", "" ], [ "chandra", "fixed_fee", "1850.00" ], [ "nguyen", "fixed_fee", "2400.00" ], [ "debt", "hourly", "395.00" ] ] ) {
	body = { "matterId" : idOf( "matter." & row[ 1 ] ), "effectiveFrom" : d( -200 ), "basis" : row[ 2 ], "billingUnitMinutes" : 6, "note" : "Sample rule" };
	if ( len( row[ 3 ] ) ) {
		body[ row[ 2 ] == "hourly" ? "hourlyRate" : "fixedFeeAmount" ] = row[ 3 ];
	}
	make( "charging." & row[ 1 ], "graham", "charging-rules", body );
}

for ( row in [ [ "nguyen", "2400.00", "Fixed fee for a standard purchase", 84 ], [ "rossi", "32000.00", "Up to the end of a two-day hearing", 154 ], [ "harper", "14000.00", "Negotiated settlement", 200 ], [ "bennett", "9500.00", "Grant and simple administration", 137 ], [ "rossi2", "41000.00", "Now includes a second expert", 40 ] ] ) {
	name = replace( row[ 1 ], "2", "" );
	make( "estimate." & row[ 1 ], "daniel", "cost-estimates", { "matterId" : idOf( "matter." & name ), "amountExGst" : row[ 2 ], "basis" : "Sample estimate: " & row[ 3 ], "providedOn" : wd( -row[ 4 ] ) } );
	make( "disclosure." & row[ 1 ], "daniel", "cost-disclosures", { "matterId" : idOf( "matter." & name ), "disclosedOn" : wd( -row[ 4 ] ), "disclosureMethod" : "email", "recipientName" : "The client", "costEstimateId" : idOf( "estimate." & row[ 1 ] ), "summary" : "Sample disclosure. Not a real form." } );
}
make( "costagree.rossi", "daniel", "cost-agreements", { "matterId" : idOf( "matter.rossi" ), "title" : "Costs agreement", "termsSummary" : "Sample terms: hourly rates, billed monthly.", "documentId" : idOf( "document.costs" ) } );
act( "costagree.rossi.signed", "daniel", "cost-agreements", idOf( "costagree.rossi" ), "sign", { "signedOn" : wd( -154 ), "signedByName" : "Marco Rossifield", "evidenceNote" : "Signed copy on file" } );
make( "costagree.sale", "principal", "cost-agreements", { "matterId" : idOf( "matter.sale" ), "title" : "Costs agreement", "termsSummary" : "Sample terms, sent and not signed yet." } );

/* ---------- time and disbursements ---------- */

// matter, who, days ago, minutes, what, invoice it goes on ("" stays unbilled)
rows = [
	[ "rossi", "daniel", 150, 90, "First conference and reading the papers", "rossi1" ], [ "rossi", "daniel", 140, 180, "Drafting the statement of claim", "rossi1" ],
	[ "rossi", "sofia", 138, 120, "Putting the photos and invoices in order", "rossi1" ], [ "rossi", "principal", 130, 48, "Settling the claim", "rossi1" ],
	[ "rossi", "daniel", 60, 60, "Directions hearing", "rossi2" ], [ "rossi", "daniel", 45, 150, "Conference with the expert", "rossi2" ],
	[ "rossi", "sofia", 14, 90, "Chronology", "" ], [ "rossi", "daniel", 6, 132, "Statement of Marco Rossifield", "" ], [ "rossi", "daniel", 1, 54, "Emails with counsel", "" ],
	[ "harper", "daniel", 190, 75, "First conference", "harper1" ], [ "harper", "daniel", 120, 120, "Reviewing the other side's papers", "harper1" ], [ "harper", "daniel", 12, 66, "Drafting the offer", "" ],
	[ "kaur", "owner", 100, 60, "First conference", "kaur1" ], [ "kaur", "owner", 88, 138, "Drafting the application", "kaur1" ], [ "kaur", "sofia", 20, 72, "Collecting pay records", "" ], [ "kaur", "owner", 2, 84, "Position paper", "" ],
	[ "lease", "mei", 80, 96, "Reviewing the landlord's draft", "lease1" ], [ "lease", "mei", 50, 60, "Advice on the demolition clause", "lease1" ], [ "lease", "mei", 3, 42, "Call with the agent", "" ],
	[ "debt", "owner", 120, 48, "Letter of demand", "debt1" ], [ "debt", "owner", 60, 150, "Drafting the statement of claim", "debt1" ], [ "debt", "sofia", 9, 60, "Matching invoices", "" ],
	[ "sale", "principal", 130, 120, "Heads of agreement", "sale1" ], [ "sale", "mei", 90, 240, "First draft of the sale agreement", "sale1" ], [ "sale", "principal", 10, 90, "Second draft", "" ], [ "sale", "mei", 4, 78, "Employee schedule", "" ],
	[ "bennett", "owner", 130, 60, "First conference with the executor", "bennett1" ], [ "bennett", "sofia", 125, 180, "Preparing the application", "bennett1" ], [ "bennett", "sofia", 16, 54, "Letters to the bank and registry", "" ],
	[ "iannelli", "daniel", 60, 72, "First conference and family tree", "" ], [ "iannelli", "sofia", 40, 96, "Will search letters", "" ],
	[ "fiona", "sofia", 36, 60, "Taking will instructions", "" ], [ "fiona", "sofia", 11, 90, "Drafting the will", "" ], [ "loan", "mei", 85, 102, "Drafting the loan deed", "loan1" ],
	[ "parenting", "daniel", 30, 48, "Reviewing school letters", "" ]
];
for ( n = 1; n <= rows.len(); n++ ) {
	row = rows[ n ];
	make( "time." & n, row[ 2 ], "time-entries", { "matterId" : idOf( "matter." & row[ 1 ] ), "workDate" : wd( -row[ 3 ] ), "durationMinutes" : row[ 4 ], "staffId" : idOf( "staff." & row[ 2 ] ), "chargeable" : true, "description" : row[ 5 ] } );
}
make( "time.free", "sofia", "time-entries", { "matterId" : idOf( "matter.rossi" ), "workDate" : wd( -7 ), "durationMinutes" : 30, "staffId" : idOf( "staff.sofia" ), "chargeable" : false, "description" : "Filing" } );
make( "time.lost", "daniel", "time-entries", { "matterId" : idOf( "matter.rossi" ), "workDate" : wd( -9 ), "durationMinutes" : 36, "staffId" : idOf( "staff.daniel" ), "chargeable" : true, "description" : "Second read of the expert report" } );
act( "time.lost.off", "daniel", "time-entries", idOf( "time.lost" ), "writeoff", { "reason" : "Repeats earlier work." } );
act( "time.26.adjust", "mei", "time-entries", idOf( "time.26" ), "adjust", { "amountChange" : "-50.00", "reason" : "Agreed with the client." } );

make( "timer.sofia", "sofia", "timers", { "matterId" : idOf( "matter.rossi" ), "description" : "Hearing bundle" } );
act( "timer.sofia.stop", "sofia", "timers", idOf( "timer.sofia" ), "stop", { "description" : "Hearing bundle, first pass" } );
make( "timer.daniel", "daniel", "timers", { "matterId" : idOf( "matter.harper" ), "description" : "Reading the reply" } );

// key, matter, days ago, what, supplier, ex GST, taxed, invoice
for ( row in [
	[ "filing", "rossi", 100, "Court filing fee (sample amount)", "Sample District Court (demo)", "780.00", "gst_free", "rossi1" ], [ "expert", "rossi", 30, "Building report", "Patrick Doylebridge", "2200.00", "gst", "rossi2" ],
	[ "search", "nguyen", 70, "Title and council searches", "Sample Search Co", "310.00", "gst", "nguyen1" ], [ "search2", "chandra", 170, "Title and council searches", "Sample Search Co", "285.00", "gst", "chandra1" ],
	[ "debtfee", "debt", 55, "Court filing fee (sample amount)", "Sample Local Court (demo)", "420.00", "gst_free", "debt1" ], [ "process", "debt", 50, "Process server", "Sample Process Servers", "140.00", "gst", "" ],
	[ "value", "bennett", 110, "House valuation", "Sample Valuers", "550.00", "gst", "bennett1" ], [ "courier", "sale", 15, "Courier", "Sample Couriers", "38.00", "gst", "" ], [ "copy", "kaur", 25, "Copying", "Sample Print Shop", "64.00", "gst", "" ]
] ) {
	body = { "matterId" : idOf( "matter." & row[ 2 ] ), "incurredOn" : wd( -row[ 3 ] ), "description" : row[ 4 ], "supplier" : row[ 5 ], "paidFrom" : "firm", "amountExGst" : row[ 6 ], "taxCode" : row[ 7 ] };
	if ( row[ 7 ] == "gst" ) {
		body[ "gstAmount" ] = numberFormat( row[ 6 ] * 0.1, "0.00" );
	}
	make( "cost." & row[ 1 ], "daniel", "disbursements", body );
}
act( "cost.copy.off", "daniel", "disbursements", idOf( "cost.copy" ), "writeoff", { "reason" : "Too small to bill." } );
act( "cost.expert.paper", "daniel", "disbursements", idOf( "cost.expert" ), "attach", { "documentId" : idOf( "document.receipt" ) } );

/* ---------- invoices ---------- */

// key, matter, client, issued?, days ago to show it as issued (0 = today), days to pay
INVOICES = [
	[ "rossi1", "rossi", "rossi", true, 92, 14 ], [ "loan1", "loan", "fiona", true, 80, 14 ], [ "harper1", "harper", "harpert", true, 75, 14 ], [ "bennett1", "bennett", "margaret", true, 62, 30 ],
	[ "kaur1", "kaur", "kaur", true, 58, 14 ], [ "sale1", "sale", "coastline", true, 40, 14 ], [ "chandra1", "chandra", "chandra", true, 30, 14 ], [ "debt1", "debt", "harbourline", true, 24, 14 ],
	[ "lease1", "lease", "bluegum", true, 9, 14 ], [ "nguyen1", "nguyen", "nguyen", true, 0, 14 ], [ "rossi2", "rossi", "rossi", false, 0, 14 ], [ "sale2", "sale", "coastline", false, 0, 14 ]
];
for ( invoice in INVOICES ) {
	key = "invoice." & invoice[ 1 ];
	make( key, "graham", "invoices", { "matterId" : idOf( "matter." & invoice[ 2 ] ), "billToClientId" : idOf( "client." & invoice[ 3 ] ), "dueOn" : d( invoice[ 6 ] ), "notes" : "Sample invoice. Do not pay." } );
	times = [];
	for ( n = 1; n <= rows.len(); n++ ) {
		if ( rows[ n ][ 6 ] == invoice[ 1 ] ) {
			times.append( idOf( "time." & n ) );
		}
	}
	costs = [];
	for ( pair in [ "filing:rossi1", "expert:rossi2", "search:nguyen1", "search2:chandra1", "debtfee:debt1", "value:bennett1" ] ) {
		if ( listLast( pair, ":" ) == invoice[ 1 ] ) {
			costs.append( idOf( "cost." & listFirst( pair, ":" ) ) );
		}
	}
	picked = {};
	if ( times.len() ) {
		picked[ "timeEntryIds" ] = times;
	}
	if ( costs.len() ) {
		picked[ "disbursementIds" ] = costs;
	}
	if ( !picked.isEmpty() ) {
		act( key & ".charge", "graham", "invoices", idOf( key ), "charge", picked );
	}
	if ( listFind( "nguyen1,chandra1", invoice[ 1 ] ) ) {
		act( key & ".line", "graham", "invoices", idOf( key ), "line", { "description" : "Fixed fee for the purchase", "amountExGst" : invoice[ 1 ] == "nguyen1" ? "2400.00" : "1850.00", "taxCode" : "gst", "kind" : "fee" } );
	}
	if ( invoice[ 1 ] == "sale2" ) {
		act( key & ".line", "graham", "invoices", idOf( key ), "line", { "description" : "Inspection attendance", "amountExGst" : "450.00", "taxCode" : "gst", "kind" : "other" } );
	}
	if ( invoice[ 4 ] ) {
		act( key & ".issue", "graham", "invoices", idOf( key ), "issue", { "dueOn" : fromNow( invoice[ 6 ] ) } );
	}
}

/* ---------- payments and credits ---------- */

/** What is still owed on an invoice, as the API shows it. */
string function owedOn( required string name ){
	var shown = api( "graham", "GET", "invoices/" & idOf( "invoice." & arguments.name ) );
	return numberFormat( shown.outstanding, "0.00" );
}

/** A payment put against one invoice. */
function pay( required string key, required string invoice, required string client, required string amount, required numeric daysAgo, string method = "eft" ){
	if ( !has( "payment." & arguments.key ) ) {
		var paid = arguments.amount == "all" ? owedOn( arguments.invoice ) : arguments.amount;
		make( "payment." & arguments.key, "graham", "payments", {
			"receivedOn" : wd( -arguments.daysAgo ), "amount" : paid, "paymentMethod" : arguments.method, "reference" : "SAMPLE-" & uCase( arguments.key ), "payerClientId" : idOf( "client." & arguments.client ),
			"allocations" : [ { "invoiceId" : idOf( "invoice." & arguments.invoice ), "amount" : paid } ]
		} );
	}
}
pay( "rossi1", "rossi1", "rossi", "all", 81 );
pay( "loan1", "loan1", "fiona", "all", 71, "card" );
pay( "harper1", "harper1", "harpert", "500.00", 60 );
pay( "sale1", "sale1", "coastline", "1500.00", 27 );
pay( "bounced", "kaur1", "kaur", "300.00", 45, "cheque" );
act( "payment.bounced.back", "graham", "payments", idOf( "payment.bounced" ), "reverse", { "reason" : "The bank returned the cheque." } );
make( "payment.spare", "graham", "payments", { "receivedOn" : wd( -5 ), "amount" : "400.00", "paymentMethod" : "eft", "reference" : "SAMPLE-ACCOUNT", "payerClientId" : idOf( "client.harbourline" ), "note" : "On account. Not matched yet." } );
act( "credit.debt1", "graham", "invoices", idOf( "invoice.debt1" ), "credit", { "amount" : "110.00", "reason" : "Goodwill after a late report." } );
</cfscript>
