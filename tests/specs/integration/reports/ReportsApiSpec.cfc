/**
 * Reports (plan module F03): each one adds up to the list it comes from, its
 * Excel file says the same as the screen, and neither shows a matter behind a
 * wall, another firm's rows, or anything the role may not see.
 *
 * Fixtures are invented names and `example.test` style addresses.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-reports-";
	variables.HOST   = PREFIX & "one.test";
	variables.OTHER  = PREFIX & "two.test";

	function beforeAll(){
		super.beforeAll();
		variables.tokens          = getInstance( "ApiTokenService@core" );
		variables.firms           = getInstance( "FirmService@core" );
		variables.users           = getInstance( "UserService@core" );
		variables.roles           = getInstance( "RoleService@core" );
		variables.staffRecords    = getInstance( "StaffRepository@core" );
		variables.intakeService   = getInstance( "IntakeService@clients" );
		variables.conflictService = getInstance( "ConflictService@clients" );
		variables.clock           = getInstance( "Clock@billing" );
		variables.money           = getInstance( "Money@billing" );
		variables.today           = clock.today();
		variables.work            = getTempDirectory() & "zzt-reports-" & createUUID() & "/";
		directoryCreate( work );
		cleanup();

		variables.here  = newFirm( "one", HOST );
		variables.there = newFirm( "two", OTHER );

		// Two bills for one client, one overdue and one not; a third client far behind.
		variables.alpha = openMatter( here, "Ada Alpha", "=1+1 Alpha lease", here.clerkStaff.id );
		variables.beta  = openMatter( here, "Ben Beta", "Beta sale", here.ownerStaff.id );
		variables.gamma = openMatter( here, "Gil Gamma", "Gamma dispute", 0 );

		variables.alphaBill = bill( here, alpha, 60, 10 );
		variables.betaBill  = bill( here, beta, 120, 100 );
		variables.gammaBill = bill( here, gamma, 30, 0 );
		variables.gammaNext = bill( here, gamma, 30, -5 );

		// In June: an hour not billed and written down, a half hour written off, one not charged.
		var hour = recordTime( here, alpha, 60, "2026-06-02" );
		expectOk( call( "/api/v1/time-entries/#hour.id#/adjust", "POST", { amountChange : "-50.00", reason : "Slow", version : hour.version }, here.owner.token ), 200 );
		var wrong = recordTime( here, alpha, 30, "2026-06-03" );
		expectOk( call( "/api/v1/time-entries/#wrong.id#/writeoff", "POST", { reason : "Twice" }, here.owner.token ), 200 );
		recordTime( here, gamma, 7, "2026-06-30", false );
		recordTime( here, gamma, 60, "2026-07-01" );

		variables.theirMatter = openMatter( there, "Tara Theirs", "Their matter", there.ownerStaff.id );
		bill( there, theirMatter, 60, 45 );
	}

	function afterAll(){
		cleanup();
		if ( directoryExists( work ) ) {
			directoryDelete( work, true );
		}
		super.afterAll();
	}

	function run(){
		describe( "Reports", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			describe( "unpaid bills by age", function(){

				it( "puts each bill in its band, the client owing most first", function(){
					var report = read( "unpaid-bills-report", {}, here.owner.token );

					expect( report.today ).toBe( today );
					expect( report.invoiceCount ).toBe( 4 );
					expect( report.clients.map( ( c ) => c.clientName ) ).toBe( [ "Ben Beta", "Ada Alpha", "Gil Gamma" ] );
					expect( report.totals ).toBe( {
						"notDue"     : "330.00",
						"days1to30"  : "330.00",
						"days31to60" : "0.00",
						"days61to90" : "0.00",
						"over90"     : "660.00",
						"total"      : "1320.00"
					} );
					expect( report.clients[ 1 ].totals.over90 ).toBe( "660.00" );
					expect( report.clients[ 1 ].invoices[ 1 ].daysOverdue ).toBe( 100 );

					// Due today is not overdue, and the older of the two comes first.
					expect( report.clients[ 3 ].invoices.map( ( i ) => i.daysOverdue ) ).toBe( [ 0, 0 ] );
					expect( report.clients[ 3 ].invoices[ 1 ].id ).toBe( gammaBill.id );
				} );

				it( "changes band on the right day", function(){
					var bands = { "1" : "days1to30", "30" : "days1to30", "31" : "days31to60", "60" : "days31to60", "61" : "days61to90", "90" : "days61to90", "91" : "over90" };

					try {
						for ( var days in bands ) {
							setDue( alphaBill.id, val( days ) );

							var found = read( "unpaid-bills-report", {}, here.owner.token ).clients.filter( ( c ) => c.clientName == "Ada Alpha" )[ 1 ];

							expect( found.invoices[ 1 ].band ).toBe( bands[ days ], days & " days" );
							expect( found.totals[ bands[ days ] ] ).toBe( "330.00" );
						}
					} finally {
						setDue( alphaBill.id, 10 );
					}
				} );

				it( "adds up to the dashboard and the invoice list, after a payment, a reversal and a credit", function(){
					var paid = call( "/api/v1/payments", "POST", { amount : "130.00", receivedOn : today, paymentMethod : "eft", allocations : [ { invoiceId : betaBill.id, amount : "130.00" } ] }, here.owner.token, HOST, createUUID() );
					expectOk( paid, 201 );
					expect( reconciled() ).toBe( "1190.00" );

					expectOk( call( "/api/v1/payments/#paid.body.data.id#/reverse", "POST", { reason : "Bounced", version : paid.body.data.version }, here.owner.token ), 200 );
					expect( reconciled() ).toBe( "1320.00" );

					expectOk( call( "/api/v1/invoices/#gammaNext.id#/credit", "POST", { amount : "165.00", reason : "Agreed" }, here.owner.token, HOST, createUUID() ), 201 );
					expect( reconciled() ).toBe( "1155.00" );

					// Nothing owing on it any more, so it is not listed.
					expect( serializeJSON( read( "unpaid-bills-report", {}, here.owner.token ) ) ).notToInclude( gammaNext.invoiceNumber );
				} );

			} );

			describe( "time per person", function(){

				it( "says what became of each person's time in the period", function(){
					var report = read( "time-report", { from : "2026-06-01", to : "2026-06-30" }, here.owner.token );

					expect( report.people.len() ).toBe( 1 );

					var clerk = report.people[ 1 ];

					expect( clerk.staffName ).toBe( "Casey Clerk" );
					expect( clerk.entries ).toBe( 3 );
					expect( clerk.workedMinutes ).toBe( 97 );
					// Seven minutes is two six-minute units.
					expect( clerk.minutes ).toBe( 102 );
					expect( clerk.hourlyMinutes ).toBe( 60 );
					expect( clerk.writtenOffMinutes ).toBe( 30 );
					expect( clerk.noChargeMinutes ).toBe( 12 );
					expect( clerk.unbilledAmount ).toBe( "250.00" );
					expect( clerk.writtenOffAmount ).toBe( "150.00" );
					expect( clerk.amount ).toBe( "400.00" );
					expect( clerk.matters.map( ( m ) => m.matterNumber ) ).toBe( [ alpha.matterNumber, gamma.matterNumber ] );
					expect( clerk.matters[ 1 ] ).notToHaveKey( "staffName" );
					expect( report.totals.amount ).toBe( "400.00" );
				} );

				it( "adds up to the entries listed for the same days", function(){
					var span    = { from : "2026-04-01", to : "2026-07-31" };
					var report  = read( "time-report", span, here.owner.token );
					var listed  = call( "/api/v1/time-entries", "GET", { from : span.from, to : span.to, perPage : 100 }, here.owner.token );
					var minutes = 0;
					var billed  = [];
					var all     = [];

					for ( var entry in listed.body.data ) {
						minutes += entry.chargeableMinutes;
						all.append( entry.billableAmount );
						if ( entry.billingState == "billed" ) {
							billed.append( entry.billableAmount );
						}
					}

					expect( report.totals.entries ).toBe( listed.body.meta.total );
					expect( report.totals.minutes ).toBe( minutes );
					expect( report.totals.amount ).toBe( money.sum( all ) );
					expect( report.totals.billedAmount ).toBe( money.sum( billed ) );
					expect( report.totals.billedAmount ).toBe( "1200.00" );
					expect( report.totals.hourlyMinutes + report.totals.fixedFeeMinutes + report.totals.noChargeMinutes + report.totals.writtenOffMinutes ).toBe( minutes );
				} );

				it( "covers this month without dates, and refuses dates that make no sense", function(){
					var report = read( "time-report", {}, here.owner.token );

					expect( report.from ).toBe( left( today, 8 ) & "01" );
					expect( report.to ).toBe( today );

					for ( var bad in [ { from : "2026-07-01", to : "2026-06-01" }, { from : "June" }, { to : "2026-02-30" } ] ) {
						expect( call( "/api/v1/time-report", "GET", bad, here.owner.token ).status ).toBe( 422 );
					}
				} );

			} );

			describe( "matters by status", function(){

				it( "counts by lawyer, those with none last", function(){
					hold( beta, "on_hold" );

					try {
						var report = read( "matters-report", {}, here.owner.token );

						expect( report.by ).toBe( "lawyer" );
						expect( report.totals ).toBe( { "open" : 2, "onHold" : 1, "closed" : 0, "total" : 3 } );
						expect( report.groups.map( ( g ) => g.name ) ).toBe( [ "Casey Clerk", "Olivia Owner", "" ] );
						expect( report.groups[ 2 ].onHold ).toBe( 1 );
						expect( report.groups[ 3 ].id ).toBe( 0 );
					} finally {
						hold( beta, "open" );
					}
				} );

				it( "counts every other way too, and nothing it was not told of", function(){
					for ( var by in [ "type", "area", "stage" ] ) {
						var report = read( "matters-report", { by : by }, here.owner.token );

						expect( report.by ).toBe( by );
						expect( report.totals.total ).toBe( 3 );
					}

					expect( call( "/api/v1/matters-report", "GET", { by : "restricted" }, here.owner.token ).status ).toBe( 422 );
				} );

			} );

			describe( "names used twice", function(){

				it( "says which practice area a type is in, and which type a stage is for", function(){
					var types = [];

					for ( var area in [ "Litigation", "Family" ] ) {
						var made = call( "/api/v1/practice-areas", "POST", { name : area }, here.owner.token );
						expectOk( made, 201 );
						var type = call( "/api/v1/matter-types", "POST", { practiceAreaId : made.body.data.id, name : "Appeal" }, here.owner.token );
						expectOk( type, 201 );
						types.append( type.body.data.id );
					}

					var stage = call( "/api/v1/matter-stages", "POST", { name : "Settling", matterTypeId : types[ 1 ] }, here.owner.token );
					expectOk( stage, 201 );
					expectOk( call( "/api/v1/matters/#alpha.id#", "PATCH", { matterTypeId : types[ 1 ], stageId : stage.body.data.id }, here.owner.token ), 200 );
					expectOk( call( "/api/v1/matters/#beta.id#", "PATCH", { matterTypeId : types[ 2 ] }, here.owner.token ), 200 );

					expect( read( "matters-report", { by : "type" }, here.owner.token ).groups.map( ( g ) => g.name ) ).toBe( [ "Appeal (Family)", "Appeal (Litigation)", "" ] );
					expect( read( "matters-report", { by : "stage" }, here.owner.token ).groups.map( ( g ) => g.name ) ).toBe( [ "Settling (Appeal)", "" ] );
				} );

			} );

			describe( "who may see them", function(){

				it( "keeps the reports about money from staff until a role allows them", function(){
					for ( var name in [ "unpaid-bills-report", "time-report", "matters-report" ] ) {
						expect( call( "/api/v1/#name#", "GET", {}, "" ).status ).toBe( 401 );
						expect( call( "/api/v1/#name#", "GET", {}, here.nobody.token ).status ).toBe( 403 );
						expect( call( "/api/v1/#name#", "GET", { file : "xlsx" }, here.nobody.token ).status ).toBe( 403 );
						// Staff, given the money reports by a second role.
						expect( call( "/api/v1/#name#", "GET", {}, here.clerk.token ).status ).toBe( 200 );
						expect( call( "/api/v1/#name#", "GET", {}, here.owner.token, OTHER ).status ).toBe( 403 );
					}

					// The staff role can see bills and time, but not these.
					for ( var person in [ "staff", "mattersOnly" ] ) {
						for ( var file in [ {}, { file : "xlsx" } ] ) {
							expect( call( "/api/v1/unpaid-bills-report", "GET", file, here[ person ].token ).status ).toBe( 403 );
							expect( call( "/api/v1/time-report", "GET", file, here[ person ].token ).status ).toBe( 403 );
						}
						expect( call( "/api/v1/matters-report", "GET", {}, here[ person ].token ).status ).toBe( 200 );
					}

					expect( call( "/api/v1/invoices", "GET", {}, here.staff.token ).status ).toBe( 200 );
				} );

				it( "leaves out a matter behind a wall, from the totals and from the files", function(){
					expectOk( call( "/api/v1/matter-access", "POST", { matterId : alpha.id, userId : here.clerk.id, access : "deny" }, here.owner.token ), 201 );

					var span  = { from : "2026-04-01", to : "2026-07-31" };
					var bills = read( "unpaid-bills-report", {}, here.clerk.token );
					var time  = read( "time-report", span, here.clerk.token );
					var count = read( "matters-report", {}, here.clerk.token );

					expect( serializeJSON( [ bills, time, count ] ) ).notToInclude( "Alpha" );
					expect( bills.totals.days1to30 ).toBe( "0.00" );
					expect( time.totals.unbilledAmount ).toBe( "300.00" );
					expect( count.totals.total ).toBe( 2 );

					for ( var name in [ "unpaid-bills-report", "time-report?from=2026-04-01&to=2026-07-31", "matters-report" ] ) {
						expect( serializeJSON( workbook( name, here.clerk.token ).sheets ) ).notToInclude( "Alpha" );
						expect( serializeJSON( workbook( name, here.owner.token ).sheets ) ).toInclude( "Alpha" );
					}
				} );

				it( "leaves out a restricted matter from anyone not let in", function(){
					expectOk( call( "/api/v1/matters/#gamma.id#/restrict", "POST", {}, here.owner.token ), 200 );

					for ( var name in [ "unpaid-bills-report", "time-report?from=2026-04-01&to=2026-07-31", "matters-report" ] ) {
						expect( serializeJSON( workbook( name, here.clerk.token ).sheets ) ).notToInclude( "Gamma" );
						expect( serializeJSON( workbook( name, here.owner.token ).sheets ) ).toInclude( "Gamma" );
						expect( serializeJSON( workbook( name, here.owner.token ).sheets ) ).notToInclude( "Theirs" );
					}

					expect( read( "matters-report", {}, here.clerk.token ).totals.total ).toBe( 1 );
					expect( read( "unpaid-bills-report", {}, here.clerk.token ).clients.map( ( c ) => c.clientName ) ).toBe( [ "Ben Beta" ] );
				} );

				it( "never shows another firm's", function(){
					var span = { from : "2026-04-01", to : "2026-07-31" };
					var ours = serializeJSON( [
						read( "unpaid-bills-report", {}, here.owner.token ),
						read( "time-report", span, here.owner.token ),
						read( "matters-report", {}, here.owner.token )
					] );

					expect( ours ).notToInclude( "Theirs" );
					expect( ours ).notToInclude( "Tess" );

					var theirs = read( "unpaid-bills-report", {}, there.owner.token, OTHER );

					expect( theirs.totals.days31to60 ).toBe( "330.00" );
					expect( theirs.totals.total ).toBe( "330.00" );
					expect( read( "time-report", span, there.owner.token, OTHER ).people.map( ( p ) => p.staffName ) ).toBe( [ "Casey Clerk" ] );
					expect( read( "time-report", span, there.owner.token, OTHER ).totals.entries ).toBe( 1 );
					expect( read( "matters-report", {}, there.owner.token, OTHER ).totals.total ).toBe( 1 );
				} );

			} );

			describe( "the Excel files", function(){

				it( "hold the same totals as the screen, as numbers", function(){
					var bills  = read( "unpaid-bills-report", {}, here.owner.token );
					var book   = workbook( "unpaid-bills-report", here.owner.token );
					var last   = book.sheets[ 1 ].rows[ book.sheets[ 1 ].rows.len() ];

					expect( book.disposition ).toInclude( "unpaid-bills-#today#.xlsx" );
					expect( book.sheets.map( ( s ) => s.name ) ).toBe( [ "By client", "Invoices" ] );
					expect( last.cells[ "1" ].text ).toBe( "Total" );
					expect( last.cells[ "7" ].isNumber ).toBeTrue();
					expect( money.add( last.cells[ "7" ].text, 0 ) ).toBe( bills.totals.total );
					// The heading, then a row for each bill.
					expect( book.sheets[ 2 ].rows.len() ).toBe( bills.invoiceCount + 1 );

					var time  = read( "time-report", { from : "2026-06-01", to : "2026-06-30" }, here.owner.token );
					var hours = workbook( "time-report?from=2026-06-01&to=2026-06-30", here.owner.token );
					var sums  = hours.sheets[ 1 ].rows[ hours.sheets[ 1 ].rows.len() ];

					expect( val( sums.cells[ "2" ].text ) ).toBe( time.totals.minutes / 60 );
					expect( money.add( sums.cells[ "8" ].text, 0 ) ).toBe( time.totals.amount );

					var matters = workbook( "matters-report?by=stage", here.owner.token );

					expect( matters.sheets[ 2 ].rows.len() ).toBe( 4 );
				} );

				it( "keep a title that looks like a formula as text", function(){
					var titles = workbook( "matters-report", here.owner.token ).sheets[ 2 ].rows.map( ( r ) => r.cells[ "2" ] );
					var odd    = titles.filter( ( c ) => c.text == "=1+1 Alpha lease" );

					expect( odd.len() ).toBe( 1 );
					expect( odd[ 1 ].isNumber ).toBeFalse();
				} );

				it( "come as xlsx only", function(){
					expect( call( "/api/v1/matters-report", "GET", { file : "csv" }, here.owner.token ).status ).toBe( 422 );
				} );

			} );

		} );
	}

	/* ------------------------------------------------------------- helpers */

	private struct function newFirm( required string name, required string host ){
		var made = firms.createFirm( name = "Reports " & arguments.name, slug = PREFIX & arguments.name );
		var id   = made.getId();

		firms.addDomain( id, arguments.host, true );
		roles.seedDefaultRolesForFirm( id );

		var set = { "id" : id, "host" : arguments.host };

		for ( var person in [ "owner", "clerk", "staff", "nobody", "mattersOnly" ] ) {
			var user = users.createUser( id, person, "#person#@#arguments.host#", "demo-password-123" );

			if ( listFind( "owner,clerk,staff", person ) ) {
				users.assignRole( user.getId(), roles.getRoleBySlugForFirm( person == "owner" ? "owner" : "staff", id ).getId() );
			}

			set[ person ] = { "id" : user.getId(), "name" : person, "token" : tokens.issue( firmId = id, userId = user.getId(), name = person ).getPlainToken() };
		}

		var narrow = roles.createRole( firmId = id, name = "Matters only", slug = "matters-only" );
		roles.grantPermissions( narrow.getId(), [ "matters.view" ] );
		users.assignRole( set.mattersOnly.id, narrow.getId() );

		var accounts = roles.createRole( firmId = id, name = "Accounts", slug = "accounts" );
		roles.grantPermissions( accounts.getId(), [ "reports.money" ] );
		users.assignRole( set.clerk.id, accounts.getId() );

		set[ "ownerStaff" ] = staffRecords.insert( id, { firstName : arguments.name == "one" ? "Olivia" : "Tess", lastName : "Owner", status : "active", isFeeEarner : true, userId : set.owner.id } );
		set[ "clerkStaff" ] = staffRecords.insert( id, { firstName : "Casey", lastName : "Clerk", status : "active", isFeeEarner : true, userId : set.clerk.id } );
		expectOk( call( "/api/v1/billing-rates", "POST", { staffId : set.clerkStaff.id, effectiveFrom : "2020-01-01", hourlyRate : "300.00" }, set.owner.token, arguments.host ), 201 );

		return set;
	}

	private struct function openMatter( required struct at, required string clientName, required string title, required numeric lawyerId ){
		var actor   = { id : arguments.at.owner.id, name : "Owner" };
		var enquiry = intakeService.create(
			arguments.at.id,
			{ parties : [ { givenNames : listFirst( arguments.clientName, " " ), familyName : listRest( arguments.clientName, " " ) } ] }
		);
		var check = conflictService.run( arguments.at.id, enquiry.id, actor );

		conflictService.decide( arguments.at.id, check.id, { outcome : "no_conflict", reasons : "Checked." }, actor );

		var accepted = intakeService.accept( arguments.at.id, enquiry.id, 0 );
		var input    = { enquiryId : accepted.id, title : arguments.title };

		if ( arguments.lawyerId > 0 ) {
			input[ "responsibleStaffId" ] = arguments.lawyerId;
		}

		var res = call( "/api/v1/matters", "POST", input, arguments.at.owner.token, arguments.at.host );

		expectOk( res, 201 );

		return res.body.data;
	}

	/** The clerk's time, at $300 an hour. */
	private struct function recordTime( required struct at, required struct matter, required numeric minutes, required string workDate, boolean chargeable = true ){
		var res = call(
			"/api/v1/time-entries",
			"POST",
			{ matterId : arguments.matter.id, staffId : arguments.at.clerkStaff.id, durationMinutes : arguments.minutes, description : "Work", workDate : arguments.workDate, chargeable : arguments.chargeable },
			arguments.at.owner.token,
			arguments.at.host
		);

		expectOk( res, 201 );

		return res.body.data;
	}

	/** An issued invoice for this much of the clerk's time in April, this many days overdue. */
	private struct function bill( required struct at, required struct matter, required numeric minutes, required numeric daysOverdue ){
		recordTime( arguments.at, arguments.matter, arguments.minutes, "2026-04-01" );

		var draft  = call( "/api/v1/invoices", "POST", { matterId : arguments.matter.id, includeUnbilled : true }, arguments.at.owner.token, arguments.at.host ).body.data;
		var issued = call( "/api/v1/invoices/#draft.id#/issue", "POST", { version : draft.version }, arguments.at.owner.token, arguments.at.host, createUUID() );

		expectOk( issued, 200 );
		setDue( draft.id, arguments.daysOverdue );

		return issued.body.data;
	}

	/** Straight into the row: the API rightly refuses to issue a bill already overdue. */
	private function setDue( required numeric invoiceId, required numeric daysOverdue ){
		queryExecute(
			"UPDATE invoices SET due_on = :dueOn WHERE id = :id",
			{
				dueOn : { value : clock.addDays( today, -arguments.daysOverdue ), cfsqltype : "cf_sql_date" },
				id    : { value : arguments.invoiceId, cfsqltype : "cf_sql_bigint" }
			}
		);
	}

	private function hold( required struct matter, required string status ){
		expectOk( call( "/api/v1/matters/#arguments.matter.id#", "PATCH", { status : arguments.status }, here.owner.token ), 200 );
	}

	/** The report's total, checked against the dashboard's and the invoice list's. */
	private string function reconciled(){
		var report = read( "unpaid-bills-report", {}, here.owner.token );
		var listed = call( "/api/v1/invoices", "GET", { unpaid : true, perPage : 100 }, here.owner.token ).body.data;
		var board  = call( "/api/v1/invoice-totals", "GET", {}, here.owner.token ).body.data;

		expect( report.totals.total ).toBe( board.outstanding );
		expect( money.subtract( report.totals.total, report.totals.notDue ) ).toBe( board.overdue );
		expect( report.invoiceCount ).toBe( board.count );
		expect( report.totals.total ).toBe( money.sum( listed.map( ( i ) => i.outstanding ) ) );

		return report.totals.total;
	}

	private struct function read( required string name, required struct params, required string token, string host = HOST ){
		var res = call( "/api/v1/" & arguments.name, "GET", arguments.params, arguments.token, arguments.host );

		expectOk( res, 200 );

		return res.body.data;
	}

	/** The report's file, fetched as a browser would and read back. */
	private struct function workbook( required string address, required string token ){
		var response = {};
		var sep      = find( "?", arguments.address ) ? "&" : "?";

		cfhttp( url = "http://127.0.0.1:" & cgi.server_port & "/api/v1/" & arguments.address & sep & "file=xlsx", method = "get", result = "response", timeout = 60, getAsBinary = "yes" ) {
			cfhttpparam( type = "header", name = "Host", value = HOST );
			cfhttpparam( type = "header", name = "Authorization", value = "Bearer " & arguments.token );
		}

		expect( val( response.statusCode ) ).toBe( 200, arguments.address );

		var path = work & createUUID() & ".xlsx";

		fileWrite( path, response.fileContent );

		return {
			"disposition" : toString( response.responseHeader[ "Content-Disposition" ] ),
			"sheets"      : getInstance( "XlsxReader@imports" ).read( path ).sheets
		};
	}

	private function expectOk( required struct res, required numeric status ){
		expect( arguments.res.status ).toBe( arguments.status, serializeJSON( arguments.res.body ) );
	}

	private struct function call(
		required string uri,
		required string method,
		required struct params,
		required string token,
		string host           = HOST,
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

		return { "status" : event.getStatusCode(), "body" : isJSON( body ) ? deserializeJSON( body ) : {} };
	}

	/** Billing rows and matters go first, then the firms: see "MySQL limits how many tables one cascade may touch" in AGENTS.md. */
	private function cleanup(){
		var firmIds = "SELECT id FROM firms WHERE slug LIKE :p";

		for ( var table in [ "payment_allocations", "payments", "credit_notes", "invoices", "time_entries", "staff_billing_rates", "matters" ] ) {
			queryExecute( "DELETE FROM #table# WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		}

		queryExecute( "DELETE FROM firms WHERE slug LIKE :p", { p : PREFIX & "%" } );
	}

}
