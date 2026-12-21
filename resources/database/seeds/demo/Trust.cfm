<cfscript>
// The trust account over the last two months and this one. Included by DemoData.cfm.
// Older months are entered and reconciled first: nothing may be dated in a reconciled month.

for ( year in [ left( TODAY, 4 ), left( TODAY, 4 ) + 1 ] ) {
	make( "holiday." & year, "graham", "trust-holidays", { "holidayOn" : year & "-01-01", "name" : "New Year's Day" } );
}
make( "trust.account", "graham", "trust-accounts", { "accountName" : "Demo Law Firm law practice trust account", "institutionName" : "Sample Bank (demo)", "openedOn" : monthDay( 2, 1 ), "bsb" : "000000", "accountNumber" : "00001234", "note" : "Made-up account." } );

for ( row in [
	[ "rossi", "rossi", "rossi", "Marco Rossifield", "102 Sample Street, Leichhardt NSW 2040" ], [ "chandra", "chandra", "chandra", "Arjun Chandravale", "9/40 Sample Parade, Parramatta NSW 2150" ],
	[ "harper", "harper", "harpert", "Thomas Harperfield", "3/22 Sample Road, Penrith NSW 2750" ], [ "parenting", "parenting", "harpert", "Thomas Harperfield", "3/22 Sample Road, Penrith NSW 2750" ],
	[ "nguyen", "nguyen", "nguyen", "Linh Nguyen-Vale", "14 Example Street, Marrickville NSW 2204" ], [ "sale", "sale", "coastline", "Coastline Sample Freight Pty Ltd", "18 Placeholder Way, Wollongong NSW 2500" ],
	[ "bennett", "bennett", "margaret", "Margaret Bennettsmith", "7 Sample Crescent, Katoomba NSW 2780" ]
] ) {
	make( "ledger." & row[ 1 ], "graham", "trust-ledgers", { "trustAccountId" : idOf( "trust.account" ), "matterId" : idOf( "matter." & row[ 2 ] ), "clientId" : idOf( "client." & row[ 3 ] ), "personName" : row[ 4 ], "personAddress" : row[ 5 ] } );
}

/** Money into trust. */
function receive( required string key, required string ledger, required string amount, required string on, required string form, required string payer, required string purpose ){
	var body = { "ledgerId" : idOf( "ledger." & arguments.ledger ), "amount" : arguments.amount, "receivedOn" : arguments.on, "paymentForm" : arguments.form, "payerName" : arguments.payer, "reference" : "SAMPLE-" & uCase( arguments.key ), "purpose" : arguments.purpose };
	if ( arguments.form == "cheque" ) {
		structAppend( body, { "drawerName" : arguments.payer, "drawerBank" : "Sample Bank (demo)", "drawerBranch" : "Penrith" } );
	}
	make( "receipt." & arguments.key, "graham", "trust-receipts", body );
}

/** A written direction that lets money leave a ledger. */
function direct( required string key, required string ledger, required string basis, required string on, required string by, required string limit, required string payee, required string words, struct extra = {} ){
	var body = { "ledgerId" : idOf( "ledger." & arguments.ledger ), "basis" : arguments.basis, "givenOn" : arguments.on, "givenByName" : arguments.by, "amountLimit" : arguments.limit, "payeeName" : arguments.payee, "description" : arguments.words };
	structAppend( body, arguments.extra );
	make( "trustauth." & arguments.key, "graham", "trust-authorities", body );
}

/** Accounts prepares the month and the principal reviews it. */
function reconcile( required numeric monthsAgo, string lateDeposit = "0.00" ){
	var key = "reconcile." & monthEnd( arguments.monthsAgo );
	if ( !has( key ) ) {
		var books = api( "graham", "GET", "trust-positions?trustAccountId=#idOf( 'trust.account' )#&periodEnd=#monthEnd( arguments.monthsAgo )#" );
		make( key, "graham", "trust-reconciliations", {
			"trustAccountId" : idOf( "trust.account" ), "periodEnd" : monthEnd( arguments.monthsAgo ), "outstandingDeposits" : arguments.lateDeposit,
			"statementBalance" : numberFormat( books.cashBookBalance - arguments.lateDeposit, "0.00" )
		} );
	}
	act( key & ".review", "principal", "trust-reconciliations", idOf( key ), "review", { "note" : "Agrees with the sample statement." } );
}

if ( !has( "trust.months" ) ) {
	receive( "rossi1", "rossi", "6000.00", monthDay( 2, 5 ), "eft", "Marco Rossifield", "On account of costs" );
	receive( "chandra1", "chandra", "2348.50", monthDay( 2, 9 ), "eft", "Arjun Chandravale", "On account of costs" );
	receive( "harper1", "harper", "4000.00", monthDay( 2, 12 ), "cheque", "Thomas Harperfield", "On account of costs" );
	reconcile( 2 );

	receive( "nguyen1", "nguyen", "118500.00", monthDay( 1, 4 ), "eft", "Linh Nguyen-Vale", "Deposit for the purchase" );
	receive( "sale1", "sale", "10000.00", monthDay( 1, 10 ), "eft", "Parcelwise Example Logistics Pty Ltd", "Holding deposit" );
	receive( "wrong", "rossi", "250.00", monthDay( 1, 14 ), "eft", "Marco Rossifield", "Entered on the wrong ledger" );
	act( "receipt.wrong.back", "principal", "trust-transactions", idOf( "receipt.wrong" ), "reverse", { "reason" : "Entered on the wrong ledger.", "reversedOn" : monthDay( 1, 15 ) } );
	direct( "sale", "sale", "client_direction", monthDay( 1, 16 ), "A director of Coastline", "1200.00", "Sample Plant Inspections", "Pay the plant inspector." );
	make( "trustpay.sale", "graham", "trust-payments", { "ledgerId" : idOf( "ledger.sale" ), "authorityId" : idOf( "trustauth.sale" ), "amount" : "1200.00", "paidOn" : monthDay( 1, 18 ), "paymentForm" : "eft", "payeeName" : "Sample Plant Inspections", "reference" : "SAMPLE-EFT-1", "purpose" : "Plant inspection" } );
	act( "trustpay.sale.ok", "principal", "trust-payments", idOf( "trustpay.sale" ), "authorise" );
	receive( "bennett1", "bennett", "3000.00", monthEnd( 1 ), "cash", "Margaret Bennettsmith", "On account of costs" );
	reconcile( 1, "3000.00" );
	note( "trust.months", 0 );
}

// This month.
receive( "rossi2", "rossi", "2500.00", thisMonth( 2 ), "eft", "Marco Rossifield", "On account of costs" );
direct( "harper", "harper", "client_direction", thisMonth( 3 ), "Thomas Harperfield", "500.00", "", "Move part to the other matter." );
make( "trustmove.harper", "graham", "trust-transfers", { "fromLedgerId" : idOf( "ledger.harper" ), "toLedgerId" : idOf( "ledger.parenting" ), "amount" : "500.00", "transferredOn" : thisMonth( 4 ), "authorityId" : idOf( "trustauth.harper" ), "purpose" : "Costs of the parenting matter" } );

// Bills paid from trust on the client's written instruction. The first is paid; the second waits for a second person.
if ( !has( "trust.bills" ) ) {
	owing = owedOn( "chandra1" );
	direct( "chandra", "chandra", "costs_instruction", REAL_DAY, "Arjun Chandravale", "2348.50", "Demo Law Firm", "Pay your bill from the money you hold.", { "invoiceId" : idOf( "invoice.chandra1" ) } );
	make( "trustpay.chandra", "graham", "trust-payments", { "ledgerId" : idOf( "ledger.chandra" ), "authorityId" : idOf( "trustauth.chandra" ), "invoiceId" : idOf( "invoice.chandra1" ), "amount" : owing, "paidOn" : REAL_DAY, "paymentForm" : "eft", "payeeName" : "Demo Law Firm", "reference" : "SAMPLE-EFT-2", "purpose" : "Our costs" } );
	act( "trustpay.chandra.ok", "principal", "trust-payments", idOf( "trustpay.chandra" ), "authorise" );
	direct( "bennett", "bennett", "costs_instruction", REAL_DAY, "Margaret Bennettsmith", "3000.00", "Demo Law Firm", "Pay your bill from the money you hold.", { "invoiceId" : idOf( "invoice.bennett1" ) } );
	make( "trustpay.bennett", "graham", "trust-payments", { "ledgerId" : idOf( "ledger.bennett" ), "authorityId" : idOf( "trustauth.bennett" ), "invoiceId" : idOf( "invoice.bennett1" ), "amount" : "1000.00", "paidOn" : REAL_DAY, "paymentForm" : "eft", "payeeName" : "Demo Law Firm", "reference" : "SAMPLE-EFT-3", "purpose" : "Part of our costs" } );
	note( "trust.bills", 0 );
}
direct( "nguyen", "nguyen", "client_direction", REAL_DAY, "Linh Nguyen-Vale", "900.00", "Sample Removals", "Pay the removalist." );
make( "trustpay.nguyen", "graham", "trust-payments", { "ledgerId" : idOf( "ledger.nguyen" ), "authorityId" : idOf( "trustauth.nguyen" ), "amount" : "900.00", "paidOn" : REAL_DAY, "paymentForm" : "eft", "payeeName" : "Sample Removals", "reference" : "SAMPLE-EFT-4", "purpose" : "Removalist" } );
act( "trustpay.nguyen.no", "principal", "trust-payments", idOf( "trustpay.nguyen" ), "reject", { "reason" : "The client has changed her mind." } );
act( "trustauth.nguyen.off", "principal", "trust-authorities", idOf( "trustauth.nguyen" ), "revoke", { "reason" : "Withdrawn by the client." } );

make( "truststatement.chandra", "graham", "trust-statements", { "ledgerId" : idOf( "ledger.chandra" ), "periodFrom" : monthDay( 2, 1 ), "periodTo" : REAL_DAY, "reason" : "completion", "sentToName" : "Arjun Chandravale" } );
act( "ledger.chandra.closed", "graham", "trust-ledgers", idOf( "ledger.chandra" ), "close" );
</cfscript>
