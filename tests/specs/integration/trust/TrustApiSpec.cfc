/**
 * Trust accounting (plan module C05): accounts named as the rules require,
 * a ledger for each person for each matter, numbered receipts, payments and
 * transfers only on a written authority and never overdrawing a ledger,
 * payments authorised by someone other than their preparer, deadlines,
 * reversals instead of edits, a costs withdrawal that settles an invoice,
 * monthly reconciliations reviewed by someone else, statements, and every
 * read and write kept inside the firm and behind the matter's walls.
 *
 * Fixtures are invented names and `example.test` style addresses. The BSBs
 * and account numbers are made up.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-trust-";

	function beforeAll(){
		super.beforeAll();
		variables.tokens          = getInstance( "ApiTokenService@core" );
		variables.changeLog       = getInstance( "ChangeLogService@core" );
		variables.firms           = getInstance( "FirmService@core" );
		variables.users           = getInstance( "UserService@core" );
		variables.roles           = getInstance( "RoleService@core" );
		variables.staffRecords    = getInstance( "StaffRepository@core" );
		variables.intakeService   = getInstance( "IntakeService@clients" );
		variables.conflictService = getInstance( "ConflictService@clients" );
		variables.today           = getInstance( "Clock@billing" ).today();
		variables.accountSeq      = 0;
		cleanup();

		variables.firm  = firms.createFirm( name = "Trust One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Trust Two", slug = PREFIX & "two" );
		firms.addDomain( firm.getId(), "#PREFIX#one.test", true );
		firms.addDomain( other.getId(), "#PREFIX#two.test", true );
		roles.seedDefaultRolesForFirm( firm.getId() );
		roles.seedDefaultRolesForFirm( other.getId() );

		var ownerRole = roles.getRoleBySlugForFirm( "owner", firm.getId() ).getId();

		variables.owner = users.createUser( firm.getId(), "Owner", "o@#PREFIX#one.test", "demo-password-123" );
		users.assignRole( owner.getId(), ownerRole );
		variables.partner = users.createUser( firm.getId(), "Partner", "p@#PREFIX#one.test", "demo-password-123" );
		users.assignRole( partner.getId(), ownerRole );
		variables.clerk = users.createUser( firm.getId(), "Clerk", "c@#PREFIX#one.test", "demo-password-123" );
		users.assignRole( clerk.getId(), roles.getRoleBySlugForFirm( "staff", firm.getId() ).getId() );
		variables.nobody = users.createUser( firm.getId(), "Nobody", "n@#PREFIX#one.test", "demo-password-123" );
		variables.otherOwner = users.createUser( other.getId(), "Other", "o@#PREFIX#two.test", "demo-password-123" );
		users.assignRole( otherOwner.getId(), roles.getRoleBySlugForFirm( "owner", other.getId() ).getId() );

		variables.ownerToken      = tokens.issue( firmId = firm.getId(), userId = owner.getId(), name = "Owner" ).getPlainToken();
		variables.partnerToken    = tokens.issue( firmId = firm.getId(), userId = partner.getId(), name = "Partner" ).getPlainToken();
		variables.clerkToken      = tokens.issue( firmId = firm.getId(), userId = clerk.getId(), name = "Clerk" ).getPlainToken();
		variables.nobodyToken     = tokens.issue( firmId = firm.getId(), userId = nobody.getId(), name = "Nobody" ).getPlainToken();
		variables.otherOwnerToken = tokens.issue( firmId = other.getId(), userId = otherOwner.getId(), name = "Other" ).getPlainToken();

		variables.ownerUser = { id : owner.getId(), name : "Owner" };

		variables.clerkStaff = staffRecords.insert( firm.getId(), { firstName : "Casey", lastName : "Clerk", status : "active", isFeeEarner : true, userId : clerk.getId() } );

		expect( call( "/api/v1/billing-rates", "POST", { staffId : clerkStaff.id, effectiveFrom : "2020-01-01", hourlyRate : "300.00" }, ownerToken ).status ).toBe( 201 );

		variables.account = newAccount();
	}

	function afterAll(){
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "Trust", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			describe( "accounts and ledgers", function(){

				it( "names a general trust account as the rules require, and keeps its BSB and number", function(){
					var unnamed = call(
						"/api/v1/trust-accounts",
						"POST",
						{ accountName : "Trust One Client Money", institutionName : "Example Bank", bsb : "062000", accountNumber : "90000001", openedOn : "2020-01-01" },
						ownerToken
					);

					expect( unnamed.status ).toBe( 422 );
					expect( unnamed.body.error.fieldErrors ).toHaveKey( "accountName" );

					var badBsb = call(
						"/api/v1/trust-accounts",
						"POST",
						{ accountName : "Trust One Law Practice Trust Account", institutionName : "Example Bank", bsb : "06200", accountNumber : "90000001", openedOn : "2020-01-01" },
						ownerToken
					);

					expect( badBsb.status ).toBe( 422 );
					expect( badBsb.body.error.fieldErrors ).toHaveKey( "bsb" );

					expect( account.bsb ).toBe( "062-000" );
					expect( account.status ).toBe( "open" );
					expect( account.accountKind ).toBe( "general" );

					// The same BSB and number twice is the same account.
					expect( call(
						"/api/v1/trust-accounts",
						"POST",
						{ accountName : "Trust One Law Practice Trust A/C", institutionName : "Example Bank", bsb : account.bsb, accountNumber : account.accountNumber, openedOn : "2020-01-01" },
						ownerToken
					).status ).toBe( 409 );

					// Renaming keeps the phrase; the BSB does not change.
					var renamed = call( "/api/v1/trust-accounts/#account.id#", "PUT", { accountName : "Renamed", version : account.version }, ownerToken );

					expect( renamed.status ).toBe( 422 );

					var noted = call( "/api/v1/trust-accounts/#account.id#", "PUT", { note : "Main account", bsb : "111-111", version : account.version }, ownerToken );

					expect( noted.status ).toBe( 200, serializeJSON( noted.body ) );
					expect( noted.body.data.bsb ).toBe( "062-000" );
					variables.account = noted.body.data;
				} );

				it( "opens a ledger for a person on a matter, numbered within the account", function(){
					var matter = openMatter( "Lena Ledger", "Ledger test" );
					var first  = openLedger( matter.id, "Lena Ledger" );
					var second = openLedger( matter.id, "Leo Ledger" );

					expect( second.ledgerNumber ).toBe( first.ledgerNumber + 1 );
					expect( first.matterNumber ).toBe( matter.matterNumber );
					expect( first.matterDescription ).toInclude( "Ledger test" );
					expect( first.balance ).toBe( "0.00" );
					expect( first.accountName ).toBe( account.accountName );

					var noAddress = call( "/api/v1/trust-ledgers", "POST", { trustAccountId : account.id, matterId : matter.id, personName : "No Address" }, ownerToken );

					expect( noAddress.status ).toBe( 422 );

					var listed = call( "/api/v1/trust-ledgers", "GET", { matterId : matter.id }, clerkToken );

					expect( listed.status ).toBe( 200 );
					expect( listed.body.data.len() ).toBe( 2 );
				} );

				it( "closes a ledger only at nothing, and an account only when every ledger is", function(){
					var matter = openMatter( "Cleo Close", "Close test" );
					var empty  = openLedger( matter.id, "Cleo Close" );
					var held   = openLedger( matter.id, "Hal Held" );

					receive( held.id, "50.00", "2021-01-04" );

					var refused = call( "/api/v1/trust-ledgers/#held.id#/close", "POST", { version : held.version }, ownerToken );

					expect( refused.status ).toBe( 422, serializeJSON( refused.body ) );

					var closed = call( "/api/v1/trust-ledgers/#empty.id#/close", "POST", { version : empty.version }, ownerToken );

					expect( closed.status ).toBe( 200, serializeJSON( closed.body ) );
					expect( closed.body.data.status ).toBe( "closed" );

					// Nothing more is received into a closed ledger.
					expect( call(
						"/api/v1/trust-receipts",
						"POST",
						{ ledgerId : empty.id, amount : "1", receivedOn : "2021-01-05", paymentForm : "eft", payerName : "Cleo Close", purpose : "Late" },
						ownerToken,
						"#PREFIX#one.test",
						createUUID()
					).status ).toBe( 422 );

					expect( call( "/api/v1/trust-accounts/#account.id#/close", "POST", { version : account.version }, ownerToken ).status ).toBe( 422 );

					var spare = newAccount();
					var shut  = call( "/api/v1/trust-accounts/#spare.id#/close", "POST", { version : spare.version }, ownerToken );

					expect( shut.status ).toBe( 200, serializeJSON( shut.body ) );
					expect( shut.body.data.status ).toBe( "closed" );
				} );

			} );

			describe( "receipts", function(){

				it( "numbers receipts in order, and a repeated key does not post twice", function(){
					var ledger = openLedger( openMatter( "Rita Receipt", "Receipt test" ).id, "Rita Receipt" );
					var key    = createUUID();
					var input  = { ledgerId : ledger.id, amount : "1500.00", receivedOn : "2021-02-01", paymentForm : "eft", payerName : "Rita Receipt", purpose : "Deposit on purchase" };
					var first  = call( "/api/v1/trust-receipts", "POST", input, ownerToken, "#PREFIX#one.test", key );

					expect( first.status ).toBe( 201, serializeJSON( first.body ) );
					expect( first.body.data.kind ).toBe( "receipt" );
					expect( first.body.data.status ).toBe( "posted" );
					expect( first.body.data.entries.len() ).toBe( 1 );
					expect( first.body.data ).notToHaveKey( "idempotencyKey" );

					var repeat = call( "/api/v1/trust-receipts", "POST", input, ownerToken, "#PREFIX#one.test", key );

					expect( repeat.status ).toBe( 200 );
					expect( repeat.body.data.id ).toBe( first.body.data.id );

					var next = receive( ledger.id, "20.00", "2021-02-02" );

					expect( next.transactionNumber ).toBe( first.body.data.transactionNumber + 1 );

					var keyless = call( "/api/v1/trust-receipts", "POST", input, ownerToken );

					expect( keyless.status ).toBe( 422 );
					expect( keyless.body.error.fieldErrors ).toHaveKey( "idempotencyKey" );

					var shown = call( "/api/v1/trust-ledgers/#ledger.id#", "GET", {}, clerkToken );

					expect( shown.status ).toBe( 200 );
					expect( shown.body.data.balance ).toBe( "1520.00" );
					expect( shown.body.data.entries.len() ).toBe( 2 );
					expect( shown.body.data.entries[ 2 ].balance ).toBe( "1520.00" );
					expect( shown.body.data.closingBalance ).toBe( "1520.00" );

					// One period, with the balance brought forward.
					var period = call( "/api/v1/trust-ledgers/#ledger.id#", "GET", { from : "2021-02-02", to : "2021-02-28" }, clerkToken );

					expect( period.body.data.openingBalance ).toBe( "1500.00" );
					expect( period.body.data.entries.len() ).toBe( 1 );
				} );

				it( "records a cheque's drawer, and refuses future dates and bad amounts", function(){
					var ledger = openLedger( openMatter( "Chet Cheque", "Cheque test" ).id, "Chet Cheque" );
					var base   = { ledgerId : ledger.id, amount : "100", receivedOn : "2021-02-01", paymentForm : "cheque", payerName : "Chet Cheque", purpose : "Costs on account" };
					var noDrawer = call( "/api/v1/trust-receipts", "POST", base, ownerToken, "#PREFIX#one.test", createUUID() );

					expect( noDrawer.status ).toBe( 422 );
					expect( noDrawer.body.error.fieldErrors ).toHaveKey( "drawerName" );

					var withDrawer = duplicate( base );

					withDrawer[ "drawerName" ]  = "Chet Cheque";
					withDrawer[ "drawerBank" ]  = "Example Bank";
					withDrawer[ "depositedOn" ] = "2021-02-02";

					var made = call( "/api/v1/trust-receipts", "POST", withDrawer, ownerToken, "#PREFIX#one.test", createUUID() );

					expect( made.status ).toBe( 201, serializeJSON( made.body ) );
					expect( made.body.data.drawerName ).toBe( "Chet Cheque" );

					var future = duplicate( withDrawer );

					future[ "receivedOn" ] = "2099-01-01";
					expect( call( "/api/v1/trust-receipts", "POST", future, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 422 );

					var negative = duplicate( withDrawer );

					negative[ "amount" ] = "-5";
					expect( call( "/api/v1/trust-receipts", "POST", negative, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 422 );
				} );

			} );

			describe( "payments and transfers", function(){

				it( "pays out only on an authority, by cheque or EFT, and never overdraws the ledger", function(){
					var ledger = openLedger( openMatter( "Pat Payee", "Payment test" ).id, "Pat Payee" );

					receive( ledger.id, "500.00", "2021-03-01" );

					var authority = authorise( ledger.id, "client_direction", "300.00", "Pat Payee" );
					var base      = { ledgerId : ledger.id, amount : "200.00", paidOn : "2021-03-05", paymentForm : "eft", payeeName : "Pat Payee", reference : "EFT-1", purpose : "Refund to client", authorityId : authority.id };

					var cash = duplicate( base );

					cash[ "paymentForm" ] = "cash";
					expect( call( "/api/v1/trust-payments", "POST", cash, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 422 );

					var someoneElse = duplicate( base );

					someoneElse[ "payeeName" ] = "Someone Else";
					expect( call( "/api/v1/trust-payments", "POST", someoneElse, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 422 );

					var noAuthority = duplicate( base );

					structDelete( noAuthority, "authorityId" );
					expect( call( "/api/v1/trust-payments", "POST", noAuthority, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 422 );

					// Dated before the money arrived, it would have overdrawn the ledger then.
					var backDated = duplicate( base );

					backDated[ "paidOn" ] = "2021-02-01";

					var early = call( "/api/v1/trust-payments", "POST", backDated, ownerToken, "#PREFIX#one.test", createUUID() );

					expect( early.status ).toBe( 422 );
					expect( early.body.error.fieldErrors ).toHaveKey( "amount" );

					// Staff look; they do not withdraw.
					expect( call( "/api/v1/trust-payments", "POST", base, clerkToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 403 );

					var paymentKey = createUUID();
					var paid       = pay( base, paymentKey );

					expect( paid.status ).toBe( 201, serializeJSON( paid.body ) );
					expect( paid.body.data.preparedByName ).toBe( "Owner" );
					expect( paid.body.data.authorisedByName ).toBe( "Partner" );

					// A key belongs to one request: not to a receipt, nor to someone else.
					expect( call(
						"/api/v1/trust-receipts",
						"POST",
						{ ledgerId : ledger.id, amount : "1", receivedOn : "2021-03-05", paymentForm : "eft", payerName : "x", purpose : "x" },
						ownerToken,
						"#PREFIX#one.test",
						paymentKey
					).status ).toBe( 409 );
					expect( call( "/api/v1/trust-payments", "POST", base, partnerToken, "#PREFIX#one.test", paymentKey ).status ).toBe( 409 );
					expect( paid.body.data.entries[ 1 ].amount ).toBe( "-200.00" );

					// The authority has $100 left.
					expect( call( "/api/v1/trust-authorities/#authority.id#", "GET", {}, clerkToken ).body.data.remaining ).toBe( "100.00" );

					var tooMuch = duplicate( base );

					tooMuch[ "amount" ] = "150.00";

					var over = call( "/api/v1/trust-payments", "POST", tooMuch, ownerToken, "#PREFIX#one.test", createUUID() );

					expect( over.status ).toBe( 422 );
					expect( over.body.error.fieldErrors ).toHaveKey( "amount" );

					// A larger authority still cannot take the ledger below nothing.
					var bigger = authorise( ledger.id, "client_direction", "5000.00", "" );
					var overdraw = duplicate( base );

					overdraw[ "amount" ]      = "300.01";
					overdraw[ "authorityId" ] = bigger.id;

					var refused = call( "/api/v1/trust-payments", "POST", overdraw, ownerToken, "#PREFIX#one.test", createUUID() );

					expect( refused.status ).toBe( 422 );
					expect( refused.body.error.fieldErrors ).toHaveKey( "amount" );
					expect( call( "/api/v1/trust-ledgers/#ledger.id#", "GET", {}, clerkToken ).body.data.balance ).toBe( "300.00" );

					// A revoked authority is no authority.
					var revoked = call( "/api/v1/trust-authorities/#bigger.id#/revoke", "POST", { reason : "Withdrawn by client", version : bigger.version }, ownerToken );

					expect( revoked.status ).toBe( 200, serializeJSON( revoked.body ) );
					overdraw[ "amount" ] = "10.00";
					expect( call( "/api/v1/trust-payments", "POST", overdraw, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 422 );
				} );

				it( "transfers between two ledgers of one account, and a reversal puts it back", function(){
					var matter = openMatter( "Tia Transfer", "Transfer test" );
					var source = openLedger( matter.id, "Tia Transfer" );
					var target = openLedger( matter.id, "Tom Transfer" );

					receive( source.id, "500.00", "2021-04-01" );

					var authority = authorise( source.id, "client_direction", "300.00", "" );
					var moved = call(
						"/api/v1/trust-transfers",
						"POST",
						{ fromLedgerId : source.id, toLedgerId : target.id, amount : "300.00", transferredOn : "2021-04-02", purpose : "Moved at client's direction", authorityId : authority.id },
						ownerToken,
						"#PREFIX#one.test",
						createUUID()
					);

					expect( moved.status ).toBe( 201, serializeJSON( moved.body ) );
					expect( moved.body.data.entries.len() ).toBe( 2 );
					expect( balanceOf( source.id ) ).toBe( "200.00" );
					expect( balanceOf( target.id ) ).toBe( "300.00" );

					expect( call(
						"/api/v1/trust-transfers",
						"POST",
						{ fromLedgerId : source.id, toLedgerId : source.id, amount : "1", transferredOn : "2021-04-02", purpose : "x", authorityId : authority.id },
						ownerToken,
						"#PREFIX#one.test",
						createUUID()
					).status ).toBe( 422 );

					var undone = call( "/api/v1/trust-transactions/#moved.body.data.id#/reverse", "POST", { reason : "Wrong ledger", version : moved.body.data.version }, ownerToken, "#PREFIX#one.test", createUUID() );

					expect( undone.status ).toBe( 201, serializeJSON( undone.body ) );
					expect( undone.body.data.reversesId ).toBe( moved.body.data.id );
					expect( balanceOf( source.id ) ).toBe( "500.00" );
					expect( balanceOf( target.id ) ).toBe( "0.00" );
					expect( call( "/api/v1/trust-transactions/#moved.body.data.id#", "GET", {}, clerkToken ).body.data.status ).toBe( "reversed" );
				} );

				it( "records a dishonoured receipt even when it leaves the ledger in debit", function(){
					var ledger = openLedger( openMatter( "Dora Dishonour", "Dishonour test" ).id, "Dora Dishonour" );
					var cheque = call(
						"/api/v1/trust-receipts",
						"POST",
						{ ledgerId : ledger.id, amount : "400.00", receivedOn : "2021-05-03", paymentForm : "cheque", drawerName : "Dora Dishonour", payerName : "Dora Dishonour", purpose : "Settlement funds" },
						ownerToken,
						"#PREFIX#one.test",
						createUUID()
					).body.data;
					var authority = authorise( ledger.id, "client_direction", "300.00", "" );

					expect( pay( { ledgerId : ledger.id, amount : "300.00", paidOn : "2021-05-04", paymentForm : "cheque", payeeName : "Vendor", reference : "000123", purpose : "Settlement", authorityId : authority.id } ).status ).toBe( 201 );

					// Without a version, or with a stale one, nothing happens.
					expect( call( "/api/v1/trust-transactions/#cheque.id#/reverse", "POST", { reason : "Dishonoured" }, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 422 );
					expect( call( "/api/v1/trust-transactions/#cheque.id#/reverse", "POST", { reason : "Dishonoured", version : cheque.version + 5 }, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 409 );

					var key      = createUUID();
					var reversed = call( "/api/v1/trust-transactions/#cheque.id#/reverse", "POST", { reason : "Dishonoured", version : cheque.version }, ownerToken, "#PREFIX#one.test", key );

					expect( reversed.status ).toBe( 201, serializeJSON( reversed.body ) );
					expect( reversed.body.data.ledgersInDebit.len() ).toBe( 1 );
					expect( reversed.body.data.ledgersInDebit[ 1 ].balance ).toBe( "-300.00" );
					expect( balanceOf( ledger.id ) ).toBe( "-300.00" );

					var inDebit = call( "/api/v1/trust-ledgers", "GET", { inDebit : true, trustAccountId : account.id }, clerkToken ).body.data;

					expect( inDebit.filter( ( row ) => row.id == ledger.id ).len() ).toBe( 1 );
					expect( held( clerkToken ).inDebit ).toBe( 1 );

					// The same request again answers with the reversal; another is refused.
					var repeat = call( "/api/v1/trust-transactions/#cheque.id#/reverse", "POST", { reason : "Dishonoured", version : cheque.version }, ownerToken, "#PREFIX#one.test", key );

					expect( repeat.status ).toBe( 200 );
					expect( repeat.body.data.id ).toBe( reversed.body.data.id );
					expect( call( "/api/v1/trust-transactions/#cheque.id#/reverse", "POST", { reason : "Again", version : cheque.version + 1 }, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 422 );
					expect( call( "/api/v1/trust-transactions/#reversed.body.data.id#/reverse", "POST", { reason : "Undo", version : reversed.body.data.version }, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 422 );

					// Bring the ledger back to nothing for the account's later checks.
					receive( ledger.id, "300.00", "2021-05-10" );
				} );

				it( "posts a payment only when someone other than its preparer authorises it", function(){
					var ledger = openLedger( openMatter( "Tess Twoperson", "Two person test" ).id, "Tess Twoperson" );

					receive( ledger.id, "500.00", "2021-09-01" );

					var authority = authorise( ledger.id, "client_direction", "500.00", "" );
					var input     = { ledgerId : ledger.id, amount : "200.00", paidOn : "2021-09-02", paymentForm : "eft", payeeName : "Vendor", reference : "EFT-9", purpose : "Settlement", authorityId : authority.id };
					var key       = createUUID();
					var prepared  = call( "/api/v1/trust-payments", "POST", input, ownerToken, "#PREFIX#one.test", key );

					expect( prepared.status ).toBe( 201, serializeJSON( prepared.body ) );
					expect( prepared.body.data.status ).toBe( "pending" );
					expect( prepared.body.data.recordBy ).toBe( "2021-09-09" );
					expect( prepared.body.data ).notToHaveKey( "idempotencyKey" );

					// Nothing has been paid, and the same key prepares it once.
					expect( balanceOf( ledger.id ) ).toBe( "500.00" );
					expect( call( "/api/v1/trust-authorities/#authority.id#", "GET", {}, ownerToken ).body.data.remaining ).toBe( "500.00" );
					expect( call( "/api/v1/trust-transactions", "GET", { ledgerId : ledger.id, kind : "payment" }, ownerToken ).body.data.len() ).toBe( 0 );

					var repeat = call( "/api/v1/trust-payments", "POST", input, ownerToken, "#PREFIX#one.test", key );

					expect( repeat.status ).toBe( 200 );
					expect( repeat.body.data.id ).toBe( prepared.body.data.id );
					expect( call(
						"/api/v1/trust-receipts",
						"POST",
						{ ledgerId : ledger.id, amount : "1", receivedOn : "2021-09-02", paymentForm : "eft", payerName : "x", purpose : "x" },
						ownerToken,
						"#PREFIX#one.test",
						key
					).status ).toBe( 409 );

					var route = "/api/v1/trust-payments/#prepared.body.data.id#";
					var sent  = { version : prepared.body.data.version };

					var own = call( route & "/authorise", "POST", sent, ownerToken );

					expect( own.status ).toBe( 422, serializeJSON( own.body ) );
					expect( call( route & "/authorise", "POST", sent, clerkToken ).status ).toBe( 403 );
					expect( call( route & "/authorise", "POST", {}, partnerToken ).status ).toBe( 422 );
					expect( call( route & "/authorise", "POST", { version : 99 }, partnerToken ).status ).toBe( 409 );
					expect( balanceOf( ledger.id ) ).toBe( "500.00" );

					var listed = call( "/api/v1/trust-payments", "GET", { status : "pending", ledgerId : ledger.id }, clerkToken );

					expect( listed.status ).toBe( 200, serializeJSON( listed.body ) );
					expect( listed.body.data.len() ).toBe( 1 );

					var done = call( route & "/authorise", "POST", sent, partnerToken );

					expect( done.status ).toBe( 201, serializeJSON( done.body ) );
					expect( done.body.data.preparedByName ).toBe( "Owner" );
					expect( done.body.data.authorisedByName ).toBe( "Partner" );
					expect( balanceOf( ledger.id ) ).toBe( "300.00" );

					// Authorised again it answers with the same posting; nobody can reject it now.
					var again = call( route & "/authorise", "POST", sent, partnerToken );

					expect( again.status ).toBe( 200, serializeJSON( again.body ) );
					expect( again.body.data.id ).toBe( done.body.data.id );
					expect( balanceOf( ledger.id ) ).toBe( "300.00" );
					expect( call( route & "/reject", "POST", { reason : "x", version : call( route, "GET", {}, ownerToken ).body.data.version }, partnerToken ).status ).toBe( 422 );
				} );

				it( "lets one person do both only while their own firm allows it", function(){
					var ledger = openLedger( openMatter( "Solly Sole", "Sole test" ).id, "Solly Sole" );
					var host   = "#PREFIX#two.test";

					receive( ledger.id, "100.00", "2021-07-01" );

					var first  = preparedPayment( ledger.id );
					var second = preparedPayment( ledger.id );

					// Off to begin with, and another firm's choice changes nothing here.
					expect( call( "/api/v1/trust-settings", "GET", {}, clerkToken ).body.data.soleAuthoriser ).toBeFalse();
					expect( call( "/api/v1/trust-settings", "PUT", { soleAuthoriser : true }, otherOwnerToken, host ).status ).toBe( 200 );
					expect( call( "/api/v1/trust-settings", "GET", {}, ownerToken ).body.data.soleAuthoriser ).toBeFalse();
					expect( call( "/api/v1/trust-payments/#first.id#/authorise", "POST", { version : first.version }, ownerToken ).status ).toBe( 422 );

					expect( call( "/api/v1/trust-settings", "PUT", { soleAuthoriser : true }, clerkToken ).status ).toBe( 403 );
					expect( call( "/api/v1/trust-settings", "PUT", { soleAuthoriser : "maybe" }, ownerToken ).status ).toBe( 422 );

					var allowed = call( "/api/v1/trust-settings", "PUT", { soleAuthoriser : true }, ownerToken );

					expect( allowed.status ).toBe( 200, serializeJSON( allowed.body ) );
					expect( allowed.body.data.soleAuthoriser ).toBeTrue();

					var done = call( "/api/v1/trust-payments/#first.id#/authorise", "POST", { version : first.version }, ownerToken );

					expect( done.status ).toBe( 201, serializeJSON( done.body ) );
					expect( done.body.data.preparedByName ).toBe( "Owner" );
					expect( done.body.data.authorisedByName ).toBe( "Owner" );
					expect( balanceOf( ledger.id ) ).toBe( "95.00" );

					// Turned off, the rule is back.
					expect( call( "/api/v1/trust-settings", "PUT", { soleAuthoriser : false }, ownerToken ).body.data.soleAuthoriser ).toBeFalse();
					expect( call( "/api/v1/trust-payments/#second.id#/authorise", "POST", { version : second.version }, ownerToken ).status ).toBe( 422 );
					expect( balanceOf( ledger.id ) ).toBe( "95.00" );
				} );

				it( "checks a payment again when it is authorised, and never pays a rejected one", function(){
					var ledger = openLedger( openMatter( "Rhea Recheck", "Recheck test" ).id, "Rhea Recheck" );

					receive( ledger.id, "300.00", "2021-09-01" );

					var authority = authorise( ledger.id, "client_direction", "900.00", "" );
					var input     = { ledgerId : ledger.id, amount : "200.00", paidOn : "2021-09-02", paymentForm : "eft", payeeName : "Vendor", reference : "EFT-10", purpose : "Settlement", authorityId : authority.id };
					var first     = call( "/api/v1/trust-payments", "POST", input, ownerToken, "#PREFIX#one.test", createUUID() ).body.data;
					var second    = call( "/api/v1/trust-payments", "POST", input, ownerToken, "#PREFIX#one.test", createUUID() ).body.data;

					expect( call( "/api/v1/trust-payments/#first.id#/authorise", "POST", { version : first.version }, partnerToken ).status ).toBe( 201 );

					// Both passed when prepared; the money is there for one.
					var short = call( "/api/v1/trust-payments/#second.id#/authorise", "POST", { version : second.version }, partnerToken );

					expect( short.status ).toBe( 422 );
					expect( short.body.error.fieldErrors ).toHaveKey( "amount" );
					expect( balanceOf( ledger.id ) ).toBe( "100.00" );

					expect( call( "/api/v1/trust-payments/#second.id#/reject", "POST", { version : second.version }, partnerToken ).status ).toBe( 422 );

					var rejected = call( "/api/v1/trust-payments/#second.id#/reject", "POST", { reason : "Paid already", version : second.version }, ownerToken );

					expect( rejected.status ).toBe( 200, serializeJSON( rejected.body ) );
					expect( rejected.body.data.status ).toBe( "rejected" );
					receive( ledger.id, "500.00", "2021-09-01" );
					expect( call( "/api/v1/trust-payments/#second.id#/authorise", "POST", { version : rejected.body.data.version }, partnerToken ).status ).toBe( 422 );
					expect( balanceOf( ledger.id ) ).toBe( "600.00" );
				} );

				it( "settles an invoice from trust, and reversing the trust payment reopens it", function(){
					var invoice = issuedInvoice( "Ivy Invoice", 60 );
					var ledger  = openLedger( invoice.matterId, "Ivy Invoice" );

					receive( ledger.id, "1000.00", "2021-06-01" );

					// A costs payment needs a costs authority.
					var direction = authorise( ledger.id, "client_direction", "1000.00", "" );
					var input     = { ledgerId : ledger.id, amount : invoice.total, paidOn : today, paymentForm : "eft", payeeName : "Trust One", reference : "COSTS-1", purpose : "Legal costs", authorityId : direction.id, invoiceId : invoice.id };

					expect( call( "/api/v1/trust-payments", "POST", input, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 422 );

					var noInvoice = call(
						"/api/v1/trust-authorities",
						"POST",
						{ ledgerId : ledger.id, basis : "costs_bill", givenByName : "Owner", givenOn : today, amountLimit : invoice.total, description : "Bill given" },
						ownerToken
					);

					expect( noInvoice.status ).toBe( 422 );
					expect( noInvoice.body.error.fieldErrors ).toHaveKey( "invoiceId" );

					// Nor before the bill was given.
					var early = call(
						"/api/v1/trust-authorities",
						"POST",
						{ ledgerId : ledger.id, basis : "costs_bill", givenByName : "Owner", givenOn : "2021-06-15", amountLimit : invoice.total, description : "Too early", invoiceId : invoice.id },
						ownerToken
					);

					expect( early.status ).toBe( 422 );
					expect( early.body.error.fieldErrors ).toHaveKey( "givenOn" );

					// The day the person was given the bill is what the time to object runs from.
					var undated = { ledgerId : ledger.id, basis : "costs_bill", givenByName : "Owner", givenOn : today, amountLimit : invoice.total, description : "Bill given, no objection", invoiceId : invoice.id };

					expect( call( "/api/v1/trust-authorities", "POST", undated, ownerToken ).body.error.fieldErrors ).toHaveKey( "billGivenOn" );

					var justGiven = duplicate( undated );

					justGiven[ "billGivenOn" ] = today;

					var waiting = call( "/api/v1/trust-authorities", "POST", justGiven, ownerToken );

					expect( waiting.status ).toBe( 201, serializeJSON( waiting.body ) );
					expect( waiting.body.data.effectiveOn ).toBeGT( today );
					input[ "authorityId" ] = waiting.body.data.id;

					var tooSoon = call( "/api/v1/trust-payments", "POST", input, ownerToken, "#PREFIX#one.test", createUUID() );

					expect( tooSoon.status ).toBe( 422 );
					expect( tooSoon.body.error.fieldErrors ).toHaveKey( "authorityId" );

					// Nor can the authority be said to start sooner.
					justGiven[ "effectiveOn" ] = today;
					expect( call( "/api/v1/trust-authorities", "POST", justGiven, ownerToken ).body.error.fieldErrors ).toHaveKey( "effectiveOn" );

					// A bill issued and given a month ago, and not objected to.
					var monthAgo = getInstance( "Clock@billing" ).addDays( today, -30 );

					queryExecute( "UPDATE invoices SET issued_on = :day WHERE id = :id", { day : { value : monthAgo, cfsqltype : "cf_sql_date" }, id : invoice.id } );
					undated[ "billGivenOn" ] = monthAgo;

					var costs = call( "/api/v1/trust-authorities", "POST", undated, ownerToken );

					expect( costs.status ).toBe( 201, serializeJSON( costs.body ) );
					input[ "authorityId" ] = costs.body.data.id;

					// An authority on a bill pays that bill and nothing else.
					var noBill = duplicate( input );

					structDelete( noBill, "invoiceId" );
					expect( call( "/api/v1/trust-payments", "POST", noBill, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 422 );

					var paid = pay( input );

					expect( paid.status ).toBe( 201, serializeJSON( paid.body ) );
					expect( paid.body.data.officePaymentId ).toBeGT( 0 );
					expect( call( "/api/v1/invoices/#invoice.id#", "GET", {}, ownerToken ).body.data.outstanding ).toBe( "0.00" );

					var office = call( "/api/v1/payments/#paid.body.data.officePaymentId#", "GET", {}, ownerToken ).body.data;

					expect( office.paymentMethod ).toBe( "trust" );
					expect( office.amount ).toBe( invoice.total );

					// The office side follows the trust side; it is not reversed on its own.
					expect( call( "/api/v1/payments/#office.id#/reverse", "POST", { reason : "x", version : office.version }, ownerToken ).status ).toBe( 422 );

					// Nor can "trust" be chosen for a payment received into the office account.
					expect( call(
						"/api/v1/payments",
						"POST",
						{ receivedOn : "2021-06-20", amount : "1", paymentMethod : "trust", payerName : "x" },
						ownerToken,
						"#PREFIX#one.test",
						createUUID()
					).status ).toBe( 422 );

					var undone = call( "/api/v1/trust-transactions/#paid.body.data.id#/reverse", "POST", { reason : "Paid in error", version : paid.body.data.version }, ownerToken, "#PREFIX#one.test", createUUID() );

					expect( undone.status ).toBe( 201, serializeJSON( undone.body ) );
					expect( call( "/api/v1/payments/#office.id#", "GET", {}, ownerToken ).body.data.status ).toBe( "reversed" );
					expect( call( "/api/v1/invoices/#invoice.id#", "GET", {}, ownerToken ).body.data.outstanding ).toBe( invoice.total );
					expect( balanceOf( ledger.id ) ).toBe( "1000.00" );

					var summary = call( "/api/v1/matter-trust/#invoice.matterId#", "GET", {}, clerkToken );

					expect( summary.status ).toBe( 200, serializeJSON( summary.body ) );
					expect( summary.body.data.held ).toBe( "1000.00" );
				} );

			} );

			describe( "the change log", function(){

				it( "posts only together with its log entry", function(){
					var matter = openMatter( "Lola Logged", "Logged with the posting" );
					var source = openLedger( matter.id, "Lola Logged" );
					var target = openLedger( matter.id, "Lola Second" );
					var key    = createUUID();
					var input  = { ledgerId : source.id, amount : "100.00", receivedOn : "2021-08-01", paymentForm : "eft", payerName : "Payer", purpose : "Funds held" };

					expect( callWithoutLog( "/api/v1/trust-receipts", input, ownerToken, key ).status ).toBe( 500 );
					expect( balanceOf( source.id ) ).toBe( "0.00" );

					// Nothing was kept, so the same key posts it now.
					var receipt = call( "/api/v1/trust-receipts", "POST", input, ownerToken, "#PREFIX#one.test", key );

					expect( receipt.status ).toBe( 201, serializeJSON( receipt.body ) );
					expect( call( "/api/v1/trust-receipts", "POST", input, ownerToken, "#PREFIX#one.test", key ).status ).toBe( 200 );
					expect( logged( "trust_transaction", receipt.body.data.id ) ).toBe( 1 );

					var transfer = { fromLedgerId : source.id, toLedgerId : target.id, amount : "20.00", transferredOn : "2021-08-10", purpose : "Moved", authorityId : authorise( source.id, "client_direction", "20.00", "" ).id };

					expect( callWithoutLog( "/api/v1/trust-transfers", transfer, ownerToken, createUUID() ).status ).toBe( 500 );
					expect( balanceOf( source.id ) ).toBe( "100.00" );
					expect( balanceOf( target.id ) ).toBe( "0.00" );

					var prepared = preparedPayment( source.id );
					var payUri   = "/api/v1/trust-payments/#prepared.id#";

					expect( callWithoutLog( payUri & "/authorise", { version : prepared.version }, partnerToken ).status ).toBe( 500 );
					expect( call( payUri, "GET", {}, ownerToken ).body.data.status ).toBe( "pending" );
					expect( balanceOf( source.id ) ).toBe( "100.00" );

					var paid = call( payUri & "/authorise", "POST", { version : prepared.version }, partnerToken );

					expect( paid.status ).toBe( 201, serializeJSON( paid.body ) );
					expect( logged( "trust_transaction", paid.body.data.id ) ).toBe( 1 );
					// Prepared, then authorised.
					expect( logged( "trust_payment_request", prepared.id ) ).toBe( 2 );

					var undo     = { reason : "Paid in error", version : paid.body.data.version };
					var paidUri  = "/api/v1/trust-transactions/#paid.body.data.id#";

					expect( callWithoutLog( paidUri & "/reverse", undo, ownerToken, createUUID() ).status ).toBe( 500 );
					expect( call( paidUri, "GET", {}, ownerToken ).body.data.status ).toBe( "posted" );
					expect( balanceOf( source.id ) ).toBe( "95.00" );

					var undone = call( paidUri & "/reverse", "POST", undo, ownerToken, "#PREFIX#one.test", createUUID() );

					expect( undone.status ).toBe( 201, serializeJSON( undone.body ) );
					expect( logged( "trust_transaction", undone.body.data.id ) ).toBe( 1 );
					expect( logged( "trust_transaction", paid.body.data.id ) ).toBe( 2 );
				} );

			} );

			describe( "reconciliations and statements", function(){

				it( "reconciles a month, and someone else reviews it", function(){
					var own    = newAccount();
					var ledger = openLedger( openMatter( "Rory Reconcile", "Reconcile test" ).id, "Rory Reconcile", own.id );

					receive( ledger.id, "1000.00", "2021-03-05" );

					var authority = authorise( ledger.id, "client_direction", "200.00", "" );

					expect( pay( { ledgerId : ledger.id, amount : "200.00", paidOn : "2021-03-10", paymentForm : "cheque", payeeName : "Supplier", reference : "000777", purpose : "Search fees", authorityId : authority.id } ).status ).toBe( 201 );

					// After the month: not in March's figures.
					receive( ledger.id, "50.00", "2021-04-02" );

					var position = call( "/api/v1/trust-positions", "GET", { trustAccountId : own.id, periodEnd : "2021-03-31" }, ownerToken );

					expect( position.status ).toBe( 200, serializeJSON( position.body ) );
					expect( position.body.data.cashBookBalance ).toBe( "800.00" );
					expect( position.body.data.ledgerTrialBalance ).toBe( "800.00" );
					expect( call( "/api/v1/trust-positions", "GET", { trustAccountId : own.id, periodEnd : "2021-03-31" }, clerkToken ).status ).toBe( 403 );

					expect( call( "/api/v1/trust-reconciliations", "POST", { trustAccountId : own.id, periodEnd : "2021-03-15", statementBalance : "800" }, ownerToken ).status ).toBe( 422 );
					expect( call( "/api/v1/trust-reconciliations", "POST", { trustAccountId : own.id, periodEnd : "2099-01-31", statementBalance : "800" }, ownerToken ).status ).toBe( 422 );

					// The cheque has not been presented: the bank shows $1,000.
					var made = call(
						"/api/v1/trust-reconciliations",
						"POST",
						{ trustAccountId : own.id, periodEnd : "2021-03-31", statementBalance : "1000.00", unpresentedPayments : "200.00" },
						ownerToken
					);

					expect( made.status ).toBe( 201, serializeJSON( made.body ) );
					expect( made.body.data.adjustedBankBalance ).toBe( "800.00" );
					expect( made.body.data.balanced ).toBeTrue();
					expect( call( "/api/v1/trust-reconciliations", "POST", { trustAccountId : own.id, periodEnd : "2021-03-31", statementBalance : "1000" }, ownerToken ).status ).toBe( 409 );

					var unexplained = call(
						"/api/v1/trust-reconciliations",
						"POST",
						{ trustAccountId : own.id, periodEnd : "2021-04-30", statementBalance : "850.00", otherAdjustments : "-5.00" },
						ownerToken
					);

					expect( unexplained.status ).toBe( 422 );
					expect( unexplained.body.error.fieldErrors ).toHaveKey( "adjustmentsNote" );

					var off = call( "/api/v1/trust-reconciliations", "POST", { trustAccountId : own.id, periodEnd : "2021-04-30", statementBalance : "840.00" }, ownerToken );

					expect( off.status ).toBe( 201 );
					expect( off.body.data.balanced ).toBeFalse();

					// A reconciled month takes no more postings.
					var late = call(
						"/api/v1/trust-receipts",
						"POST",
						{ ledgerId : ledger.id, amount : "5", receivedOn : "2021-04-15", paymentForm : "eft", payerName : "x", purpose : "Late entry" },
						ownerToken,
						"#PREFIX#one.test",
						createUUID()
					);

					expect( late.status ).toBe( 422 );
					expect( late.body.error.fieldErrors ).toHaveKey( "receivedOn" );

					expect( call( "/api/v1/trust-reconciliations/#made.body.data.id#/review", "POST", { version : made.body.data.version }, ownerToken ).status ).toBe( 422 );

					var reviewed = call( "/api/v1/trust-reconciliations/#made.body.data.id#/review", "POST", { note : "Agreed to bank", version : made.body.data.version }, partnerToken );

					expect( reviewed.status ).toBe( 200, serializeJSON( reviewed.body ) );
					expect( reviewed.body.data.reviewedByName ).toBe( "Partner" );
					expect( call( "/api/v1/trust-reconciliations/#made.body.data.id#/review", "POST", { version : reviewed.body.data.version }, partnerToken ).status ).toBe( 422 );

					var listed = call( "/api/v1/trust-reconciliations", "GET", { trustAccountId : own.id }, clerkToken );

					expect( listed.body.data.len() ).toBe( 2 );
					expect( listed.body.data[ 1 ].periodEnd ).toBe( "2021-04-30" );
				} );

				it( "records a statement with the figures it showed", function(){
					var ledger = openLedger( openMatter( "Stella Statement", "Statement test" ).id, "Stella Statement" );

					receive( ledger.id, "100.00", "2021-01-10" );
					receive( ledger.id, "50.00", "2021-07-10" );

					var given = call(
						"/api/v1/trust-statements",
						"POST",
						{ ledgerId : ledger.id, periodFrom : "2021-07-01", periodTo : "2021-07-31", reason : "annual", issuedOn : "2021-08-01" },
						ownerToken
					);

					expect( given.status ).toBe( 201, serializeJSON( given.body ) );
					expect( given.body.data.openingBalance ).toBe( "100.00" );
					expect( given.body.data.closingBalance ).toBe( "150.00" );
					expect( given.body.data.entryCount ).toBe( 1 );
					expect( given.body.data.sentToName ).toBe( "Stella Statement" );

					expect( call(
						"/api/v1/trust-statements",
						"POST",
						{ ledgerId : ledger.id, periodFrom : "2021-07-01", periodTo : "2021-06-30", reason : "annual" },
						ownerToken
					).status ).toBe( 422 );
					expect( call( "/api/v1/trust-statements", "POST", { ledgerId : ledger.id, periodFrom : "2021-07-01", periodTo : "2021-07-31", reason : "annual" }, clerkToken ).status ).toBe( 403 );
					expect( call( "/api/v1/trust-statements", "GET", { ledgerId : ledger.id }, clerkToken ).body.data.len() ).toBe( 1 );
				} );

			} );

			describe( "deadlines", function(){

				it( "counts working days past weekends and the firm's holidays", function(){
					var days = getInstance( "WorkingDays@trust" );
					var off  = { "2026-12-25" : true, "2026-12-28" : true, "2027-01-01" : true };

					// Friday 18 December 2026.
					expect( days.recordBy( "2026-12-18", {} ) ).toBe( "2026-12-25" );
					expect( days.recordBy( "2026-12-18", off ) ).toBe( "2026-12-29" );
					// A Saturday: Monday is the first day counted.
					expect( days.recordBy( "2026-12-05", {} ) ).toBe( "2026-12-11" );
					expect( days.reconcileBy( "2026-11-30", {} ) ).toBe( "2026-12-21" );
					// The seventh business day is Tuesday 29 December, or Thursday the 31st with the two holidays.
					expect( days.firstCostsDay( "2026-12-18", {} ) ).toBe( "2026-12-30" );
					expect( days.firstCostsDay( "2026-12-18", off ) ).toBe( "2027-01-01" );
				} );

				it( "keeps the firm's holidays and uses them, and only its own", function(){
					var host  = "#PREFIX#two.test";
					var added = call( "/api/v1/trust-holidays", "POST", { holidayOn : "2021-10-04", name : "Labour Day" }, ownerToken );

					expect( added.status ).toBe( 201, serializeJSON( added.body ) );
					expect( call( "/api/v1/trust-holidays", "POST", { holidayOn : "2021-10-04", name : "Again" }, ownerToken ).status ).toBe( 409 );
					expect( call( "/api/v1/trust-holidays", "POST", { holidayOn : "2021-10-05", name : "x" }, clerkToken ).status ).toBe( 403 );
					expect( call( "/api/v1/trust-holidays", "GET", {}, otherOwnerToken, host ).body.data.len() ).toBe( 0 );
					expect( call( "/api/v1/trust-holidays/#added.body.data.id#", "DELETE", {}, otherOwnerToken, host ).status ).toBe( 404 );

					var ledger  = openLedger( openMatter( "Dee Deadline", "Deadline test" ).id, "Dee Deadline" );
					var receipt = receive( ledger.id, "10.00", "2021-10-01" );

					// Friday 1 October 2021, with Monday the 4th off: entered years later.
					expect( receipt.recordBy ).toBe( "2021-10-11" );
					expect( receipt.recordedOn ).toBe( getInstance( "Clock@billing" ).today() );
					expect( receipt.recordedLate ).toBeTrue();
					expect( receive( ledger.id, "10.00", today ).recordedLate ).toBeFalse();

					expect( call( "/api/v1/trust-holidays/#added.body.data.id#", "DELETE", {}, ownerToken ).status ).toBe( 204 );
					expect( call( "/api/v1/trust-transactions/#receipt.id#", "GET", {}, clerkToken ).body.data.recordBy ).toBe( "2021-10-08" );
				} );

				it( "lists the months still to be reconciled, and marks one prepared late", function(){
					var own    = newAccount();
					var ledger = openLedger( openMatter( "Mona Month", "Month test" ).id, "Mona Month", own.id );
					var mine   = ( row ) => row.trustAccountId == own.id;

					// Nothing recorded before this month: nothing is due yet.
					expect( call( "/api/v1/trust-deadlines", "GET", {}, clerkToken ).body.data.reconciliations.filter( mine ).len() ).toBe( 0 );

					receive( ledger.id, "10.00", "2021-05-20" );

					var due = call( "/api/v1/trust-deadlines", "GET", {}, clerkToken );

					expect( due.status ).toBe( 200, serializeJSON( due.body ) );

					var months = due.body.data.reconciliations.filter( mine );

					expect( months[ 1 ].periodEnd ).toBe( "2021-05-31" );
					expect( months[ 1 ].dueOn ).toBe( "2021-06-21" );
					expect( months[ 1 ].overdue ).toBeTrue();
					expect( months[ 2 ].periodEnd ).toBe( "2021-06-30" );

					var made = call( "/api/v1/trust-reconciliations", "POST", { trustAccountId : own.id, periodEnd : "2021-05-31", statementBalance : "10.00" }, ownerToken );

					expect( made.status ).toBe( 201, serializeJSON( made.body ) );
					expect( made.body.data.dueOn ).toBe( "2021-06-21" );
					expect( made.body.data.preparedLate ).toBeTrue();

					var left = call( "/api/v1/trust-deadlines", "GET", {}, clerkToken ).body.data.reconciliations.filter( mine );

					expect( left.len() ).toBe( months.len() - 1 );
					expect( left[ 1 ].periodEnd ).toBe( "2021-06-30" );
					expect( call( "/api/v1/trust-deadlines", "GET", {}, nobodyToken ).status ).toBe( 403 );
					expect( call( "/api/v1/trust-deadlines", "GET", {}, otherOwnerToken, "#PREFIX#two.test" ).body.data.reconciliations.len() ).toBe( 0 );
				} );

			} );

			describe( "permissions, walls and firm separation", function(){

				it( "lets staff look but not move money, and refuses anyone without a role", function(){
					expect( call( "/api/v1/trust-accounts", "GET", {}, clerkToken ).status ).toBe( 200 );
					expect( call( "/api/v1/trust-ledgers", "GET", {}, clerkToken ).status ).toBe( 200 );
					expect( call( "/api/v1/trust-transactions", "GET", {}, clerkToken ).status ).toBe( 200 );
					expect( call( "/api/v1/trust-accounts", "POST", { accountName : "x" }, clerkToken ).status ).toBe( 403 );
					expect( call( "/api/v1/trust-receipts", "POST", { ledgerId : 1 }, clerkToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 403 );
					expect( call( "/api/v1/trust-transfers", "POST", { fromLedgerId : 1 }, clerkToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 403 );
					expect( call( "/api/v1/trust-reconciliations", "POST", { trustAccountId : account.id }, clerkToken ).status ).toBe( 403 );
					expect( call( "/api/v1/trust-ledgers", "GET", {}, nobodyToken ).status ).toBe( 403 );
					expect( call( "/api/v1/trust-accounts", "GET", {} ).status ).toBe( 401 );
				} );

				it( "keeps a walled matter's ledgers and transactions from the person walled off", function(){
					var matter  = openMatter( "Wanda Walled", "Wall test" );
					var ledger  = openLedger( matter.id, "Wanda Walled" );
					var receipt = receive( ledger.id, "75.00", "2021-08-02" );
					var waiting = preparedPayment( ledger.id );

					expect( call( "/api/v1/trust-ledgers/#ledger.id#", "GET", {}, clerkToken ).status ).toBe( 200 );
					expect( call( "/api/v1/matter-access", "POST", { matterId : matter.id, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBe( 201 );

					expect( call( "/api/v1/trust-ledgers/#ledger.id#", "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/trust-ledgers", "GET", { trustAccountId : account.id, perPage : 100 }, clerkToken ).body.data.filter( ( row ) => row.id == ledger.id ).len() ).toBe( 0 );
					expect( call( "/api/v1/trust-transactions/#receipt.id#", "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/trust-payments/#waiting.id#", "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/trust-payments", "GET", { ledgerId : ledger.id }, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/trust-payments", "GET", { perPage : 100 }, clerkToken ).body.data.filter( ( row ) => row.id == waiting.id ).len() ).toBe( 0 );
					expect( call( "/api/v1/trust-transactions", "GET", { kind : "receipt", from : "2021-08-02", to : "2021-08-02", perPage : 100 }, clerkToken ).body.data.filter( ( row ) => row.id == receipt.id ).len() ).toBe( 0 );
					expect( call( "/api/v1/trust-transactions", "GET", { ledgerId : ledger.id }, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/trust-authorities", "GET", { ledgerId : ledger.id }, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/trust-statements", "GET", { ledgerId : ledger.id }, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/matter-trust/#matter.id#", "GET", {}, clerkToken ).status ).toBe( 404 );

					// The owner still sees it.
					expect( call( "/api/v1/trust-transactions/#receipt.id#", "GET", {}, ownerToken ).status ).toBe( 200 );
				} );

				it( "adds up what is held only from ledgers the user may see, account by account", function(){
					var money   = getInstance( "Money@billing" );
					var apart   = newAccount();
					var open    = openMatter( "Hana Held", "Totals test" );
					var hidden  = openMatter( "Hugo Hidden", "Hidden totals test" );
					var seen    = openLedger( open.id, "Hana Held", apart.id );
					var walled  = openLedger( hidden.id, "Hugo Hidden", apart.id );
					var inApart = ( required struct totals ) => arguments.totals.accounts.filter( ( a ) => a.trustAccountId == apart.id )[ 1 ];

					receive( seen.id, "100.10", "2021-08-02" );
					receive( walled.id, "40.20", "2021-08-02" );

					var before = held( clerkToken );

					expect( inApart( before ).held ).toBe( "140.30" );
					expect( inApart( before ).ledgers ).toBe( 2 );
					expect( inApart( before ).inDebit ).toBe( 0 );
					expect( before.held ).toBe( money.sum( before.accounts.map( ( a ) => a.held ) ) );

					expect( call( "/api/v1/matter-access", "POST", { matterId : hidden.id, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBe( 201 );

					var after = held( clerkToken );

					expect( inApart( after ).held ).toBe( "100.10" );
					expect( inApart( after ).ledgers ).toBe( 1 );
					expect( after.held ).toBe( money.subtract( before.held, "40.20" ) );
					expect( inApart( held( ownerToken ) ).held ).toBe( "140.30" );

					// Another firm sees neither the account nor the money.
					var theirs = held( otherOwnerToken, "#PREFIX#two.test" );

					expect( theirs.held ).toBe( "0.00" );
					expect( theirs.accounts.len() ).toBe( 0 );
					expect( call( "/api/v1/trust-totals", "GET", {}, nobodyToken ).status ).toBe( 403 );
					expect( call( "/api/v1/trust-totals" ).status ).toBe( 401 );
				} );

				it( "withholds a transfer's purpose from someone walled off from the other matter", function(){
					var secret = openMatter( "Sue Secret", "Secret matter" );
					var seen   = openLedger( openMatter( "Owen Open", "Open matter" ).id, "Owen Open" );
					var hidden = openLedger( secret.id, "Sue Secret" );

					receive( seen.id, "100.00", "2021-08-04" );

					var authority = authorise( seen.id, "client_direction", "100.00", "" );
					var moved     = call(
						"/api/v1/trust-transfers",
						"POST",
						{ fromLedgerId : seen.id, toLedgerId : hidden.id, amount : "40.00", transferredOn : "2021-08-05", purpose : "For Sue Secret", authorityId : authority.id },
						ownerToken,
						"#PREFIX#one.test",
						createUUID()
					);

					expect( moved.status ).toBe( 201, serializeJSON( moved.body ) );
					expect( call( "/api/v1/trust-ledgers/#seen.id#", "GET", {}, clerkToken ).body.data.entries[ 2 ].purpose ).toBe( "For Sue Secret" );
					expect( call( "/api/v1/matter-access", "POST", { matterId : secret.id, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBe( 201 );

					// The reversal's purpose carries a typed reason, so it is withheld too.
					expect( call( "/api/v1/trust-transactions/#moved.body.data.id#/reverse", "POST", { reason : "Sue Secret objected", version : moved.body.data.version }, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 201 );

					var shown = call( "/api/v1/trust-ledgers/#seen.id#", "GET", {}, clerkToken );

					expect( shown.status ).toBe( 200 );
					expect( serializeJSON( shown.body ) ).notToInclude( "Sue Secret" );
					expect( shown.body.data.entries[ 1 ].purposeHidden ).toBeFalse();
					expect( shown.body.data.entries[ 1 ].purpose ).toBe( "Funds held" );
					expect( shown.body.data.entries[ 2 ].purposeHidden ).toBeTrue();
					expect( shown.body.data.entries[ 3 ].purposeHidden ).toBeTrue();
					// The money still adds up.
					expect( shown.body.data.entries[ 2 ].amount ).toBe( "-40.00" );
					expect( shown.body.data.balance ).toBe( "100.00" );

					expect( call( "/api/v1/trust-ledgers/#seen.id#", "GET", {}, ownerToken ).body.data.entries[ 2 ].purpose ).toBe( "For Sue Secret" );
				} );

				it( "keeps one firm's trust records out of another's reads and writes", function(){
					var matter    = openMatter( "Sam Separate", "Separation test" );
					var ledger    = openLedger( matter.id, "Sam Separate" );
					var receipt   = receive( ledger.id, "60.00", "2021-08-03" );
					var authority = authorise( ledger.id, "client_direction", "10.00", "" );
					var host      = "#PREFIX#two.test";
					var waiting   = preparedPayment( ledger.id );
					var recon     = call( "/api/v1/trust-reconciliations", "GET", { trustAccountId : account.id }, ownerToken ).body.data;

					expect( call( "/api/v1/trust-accounts", "GET", {}, otherOwnerToken, host ).body.data.filter( ( row ) => row.id == account.id ).len() ).toBe( 0 );
					expect( call( "/api/v1/trust-accounts/#account.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/trust-accounts/#account.id#", "PUT", { note : "x", version : account.version }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/trust-accounts/#account.id#/close", "POST", { version : account.version }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/trust-ledgers/#ledger.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/trust-ledgers/#ledger.id#/close", "POST", { version : ledger.version }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/trust-ledgers", "GET", {}, otherOwnerToken, host ).body.data.len() ).toBe( 0 );
					expect( call( "/api/v1/trust-ledgers", "POST", { trustAccountId : account.id, matterId : matter.id, personName : "x", personAddress : "x" }, otherOwnerToken, host ).status ).toBe( 422 );
					expect( call( "/api/v1/trust-transactions/#receipt.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/trust-transactions", "GET", {}, otherOwnerToken, host ).body.data.len() ).toBe( 0 );
					expect( call( "/api/v1/trust-transactions/#receipt.id#/reverse", "POST", { reason : "x", version : receipt.version }, otherOwnerToken, host, createUUID() ).status ).toBe( 404 );
					expect( call(
						"/api/v1/trust-receipts",
						"POST",
						{ ledgerId : ledger.id, amount : "1", receivedOn : "2021-08-03", paymentForm : "eft", payerName : "x", purpose : "x" },
						otherOwnerToken,
						host,
						createUUID()
					).status ).toBe( 422 );
					expect( call(
						"/api/v1/trust-payments",
						"POST",
						{ ledgerId : ledger.id, amount : "1", paidOn : "2021-08-03", paymentForm : "eft", payeeName : "x", reference : "x", purpose : "x", authorityId : authority.id },
						otherOwnerToken,
						host,
						createUUID()
					).status ).toBe( 422 );
					expect( call( "/api/v1/trust-payments/#waiting.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/trust-payments/#waiting.id#/authorise", "POST", { version : waiting.version }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/trust-payments/#waiting.id#/reject", "POST", { reason : "x", version : waiting.version }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/trust-payments", "GET", {}, otherOwnerToken, host ).body.data.len() ).toBe( 0 );
					expect( call( "/api/v1/trust-payments/#waiting.id#", "GET", {}, ownerToken ).body.data.status ).toBe( "pending" );
					expect( call( "/api/v1/trust-authorities/#authority.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/trust-authorities/#authority.id#/revoke", "POST", { reason : "x", version : authority.version }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/trust-authorities", "GET", { ledgerId : ledger.id }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/trust-statements", "GET", { ledgerId : ledger.id }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/trust-positions", "GET", { trustAccountId : account.id, periodEnd : "2021-03-31" }, otherOwnerToken, host ).status ).toBe( 422 );
					expect( call( "/api/v1/trust-reconciliations", "POST", { trustAccountId : account.id, periodEnd : "2021-01-31", statementBalance : "0" }, otherOwnerToken, host ).status ).toBe( 422 );
					expect( call( "/api/v1/matter-trust/#matter.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call(
						"/api/v1/trust-transfers",
						"POST",
						{ fromLedgerId : ledger.id, toLedgerId : ledger.id, amount : "1", transferredOn : "2021-08-03", purpose : "x", authorityId : authority.id },
						otherOwnerToken,
						host,
						createUUID()
					).status ).toBe( 422 );
					expect( call( "/api/v1/trust-statements", "POST", { ledgerId : ledger.id, periodFrom : "2021-08-01", periodTo : "2021-08-03", reason : "request" }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call(
						"/api/v1/trust-authorities",
						"POST",
						{ ledgerId : ledger.id, basis : "client_direction", givenByName : "x", givenOn : "2021-08-01", amountLimit : "1", description : "x" },
						otherOwnerToken,
						host
					).status ).toBe( 422 );

					for ( var row in recon ) {
						expect( call( "/api/v1/trust-reconciliations/#row.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					}
				} );

			} );

		} );
	}

	/* ----------------------------------------------------------- helpers */

	/** Make the request while the change log cannot be written. */
	private struct function callWithoutLog( required string uri, required struct params, required string token, string key = "" ){
		changeLog.setRepository( {} );

		try {
			return call( arguments.uri, "POST", arguments.params, arguments.token, "#PREFIX#one.test", arguments.key );
		} finally {
			changeLog.setRepository( getInstance( "ApiChangeRepository@core" ) );
		}
	}

	private numeric function logged( required string resourceType, required numeric id ){
		return changeLog.countForFirm( firm.getId(), arguments.resourceType, arguments.id );
	}

	/** A new open trust account with its own made-up number. */
	private struct function newAccount(){
		variables.accountSeq++;

		var res = call(
			"/api/v1/trust-accounts",
			"POST",
			{
				accountName     : "Trust One Law Practice Trust Account " & variables.accountSeq,
				institutionName : "Example Bank",
				bsb             : "062-000",
				accountNumber   : "1000" & numberFormat( variables.accountSeq, "0000" ),
				openedOn        : "2020-01-01"
			},
			ownerToken
		);

		expect( res.status ).toBe( 201, serializeJSON( res.body ) );

		return res.body.data;
	}

	private struct function openLedger( required numeric matterId, required string personName, numeric accountId = 0 ){
		var res = call(
			"/api/v1/trust-ledgers",
			"POST",
			{
				trustAccountId : arguments.accountId > 0 ? arguments.accountId : variables.account.id,
				matterId       : arguments.matterId,
				personName     : arguments.personName,
				personAddress  : "1 Example Street, Sydney NSW 2000"
			},
			ownerToken
		);

		expect( res.status ).toBe( 201, serializeJSON( res.body ) );

		return res.body.data;
	}

	private struct function receive( required numeric ledgerId, required string amount, required string receivedOn ){
		var res = call(
			"/api/v1/trust-receipts",
			"POST",
			{ ledgerId : arguments.ledgerId, amount : arguments.amount, receivedOn : arguments.receivedOn, paymentForm : "eft", payerName : "Payer", purpose : "Funds held" },
			ownerToken,
			"#PREFIX#one.test",
			createUUID()
		);

		expect( res.status ).toBe( 201, serializeJSON( res.body ) );

		return res.body.data;
	}

	private struct function authorise( required numeric ledgerId, required string basis, required string amountLimit, required string payeeName ){
		var res = call(
			"/api/v1/trust-authorities",
			"POST",
			{
				ledgerId    : arguments.ledgerId,
				basis       : arguments.basis,
				givenByName : "The client",
				givenOn     : "2020-06-01",
				amountLimit : arguments.amountLimit,
				payeeName   : arguments.payeeName,
				description : "Written direction"
			},
			ownerToken
		);

		expect( res.status ).toBe( 201, serializeJSON( res.body ) );

		return res.body.data;
	}

	/** A payment the owner prepares and the partner authorises: the answer to the last call that was made. */
	private struct function pay( required struct input, string key = createUUID() ){
		var prepared = call( "/api/v1/trust-payments", "POST", arguments.input, ownerToken, "#PREFIX#one.test", arguments.key );

		if ( prepared.status != 201 ) {
			return prepared;
		}

		return call( "/api/v1/trust-payments/#prepared.body.data.id#/authorise", "POST", { version : prepared.body.data.version }, partnerToken );
	}

	/** A $5 payment from this ledger, waiting for someone to authorise it. */
	private struct function preparedPayment( required numeric ledgerId ){
		var res = call(
			"/api/v1/trust-payments",
			"POST",
			{ ledgerId : arguments.ledgerId, amount : "5.00", paidOn : "2021-08-10", paymentForm : "eft", payeeName : "Payee", reference : "R1", purpose : "Waiting", authorityId : authorise( arguments.ledgerId, "client_direction", "5.00", "" ).id },
			ownerToken,
			"#PREFIX#one.test",
			createUUID()
		);

		expect( res.status ).toBe( 201, serializeJSON( res.body ) );

		return res.body.data;
	}

	private struct function held( required string token, string host = "#PREFIX#one.test" ){
		var res = call( "/api/v1/trust-totals", "GET", {}, arguments.token, arguments.host );

		expect( res.status ).toBe( 200, serializeJSON( res.body ) );

		return res.body.data;
	}

	private string function balanceOf( required numeric ledgerId ){
		return call( "/api/v1/trust-ledgers/#arguments.ledgerId#", "GET", {}, ownerToken ).body.data.balance;
	}

	/** An issued invoice for the clerk's time: 60 minutes at $300 is $300 plus $30 GST. */
	private struct function issuedInvoice( required string clientName, required numeric minutes ){
		var matter = openMatter( arguments.clientName, "Invoice for " & arguments.clientName );
		var time   = call( "/api/v1/time-entries", "POST", { matterId : matter.id, durationMinutes : arguments.minutes, description : "Work", workDate : "2020-04-01" }, clerkToken );

		expect( time.status ).toBe( 201, serializeJSON( time.body ) );

		var draft  = call( "/api/v1/invoices", "POST", { matterId : matter.id, includeUnbilled : true }, clerkToken ).body.data;
		var issued = call( "/api/v1/invoices/#draft.id#/issue", "POST", { version : draft.version }, ownerToken, "#PREFIX#one.test", createUUID() );

		expect( issued.status ).toBe( 200, serializeJSON( issued.body ) );

		return issued.body.data;
	}

	/** An enquiry with this prospective client, cleared and accepted. */
	private struct function acceptedEnquiry( required string clientName ){
		var enquiry = intakeService.create(
			firm.getId(),
			{ parties : [ { givenNames : listFirst( arguments.clientName, " " ), familyName : listRest( arguments.clientName, " " ) } ] }
		);
		var check = conflictService.run( firm.getId(), enquiry.id, ownerUser );

		conflictService.decide( firm.getId(), check.id, { outcome : "no_conflict", reasons : "Checked." }, ownerUser );

		return intakeService.accept( firm.getId(), enquiry.id, 0 );
	}

	private struct function openMatter( required string clientName, required string title ){
		var res = call( "/api/v1/matters", "POST", { enquiryId : acceptedEnquiry( arguments.clientName ).id, title : arguments.title }, ownerToken );

		expect( res.status ).toBe( 201, serializeJSON( res.body ) );

		return res.body.data;
	}

	private struct function call(
		required string uri,
		string method         = "GET",
		struct params         = {},
		string token          = "",
		string host           = "#PREFIX#one.test",
		string idempotencyKey = ""
	){
		setup();

		var headers = { "Host" : arguments.host };

		if ( len( arguments.token ) ) {
			headers[ "Authorization" ] = "Bearer " & arguments.token;
		}

		if ( len( arguments.idempotencyKey ) ) {
			headers[ "Idempotency-Key" ] = arguments.idempotencyKey;
		}

		var event = this.request( route = arguments.uri, params = arguments.params, headers = headers, method = arguments.method );
		var body  = event.getRenderedContent();

		return {
			"status" : event.getStatusCode(),
			"body"   : isJSON( body ) ? deserializeJSON( body ) : {}
		};
	}

	/**
	 * Trust rows, then billing rows and matters, then the firms: deleting a
	 * firm that still holds them in one statement can pass MySQL's limit on
	 * how many tables one cascade may touch.
	 */
	private function cleanup(){
		var firmIds = "SELECT id FROM firms WHERE slug LIKE :p";

		for ( var table in [
			"trust_statements",
			"trust_reconciliations",
			"trust_entries",
			"trust_payment_requests",
			"trust_transactions",
			"trust_authorities",
			"trust_ledgers",
			"trust_accounts",
			"payment_allocations",
			"payments",
			"credit_notes",
			"invoices",
			"timer_sessions",
			"time_entries",
			"disbursements",
			"cost_agreements",
			"cost_disclosures",
			"cost_estimates",
			"charging_rules",
			"staff_billing_rates"
		] ) {
			queryExecute( "DELETE FROM #table# WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		}

		queryExecute( "UPDATE matters SET parent_matter_id = NULL WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "DELETE FROM matters WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "DELETE FROM firms WHERE slug LIKE :p", { p : PREFIX & "%" } );
	}

}
