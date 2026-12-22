/**
 * Billing (plan modules C01 to C04): rates and charging rules that never
 * rewrite history, numbered estimates, signed agreements, time priced when
 * recorded, disbursements that are recovered once and never when trust paid
 * them, drafts that reserve their charges, issuing once, credit notes,
 * idempotent payments, invoices as PDFs emailed once, and every read and
 * write kept inside the firm and behind the matter's walls.
 *
 * Fixtures are invented names and `example.test` style addresses.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-billing-";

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
		variables.timeLinks       = getInstance( "TimeAllocationRepository@billing" );
		variables.invoiceDelivery = prepareMock( getInstance( "InvoiceDeliveryService@billing" ) );
		variables.emailAddresses  = getInstance( "ContactEmailRepository@clients" );
		cleanup();

		variables.firm  = firms.createFirm( name = "Billing One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Billing Two", slug = PREFIX & "two" );
		firms.addDomain( firm.getId(), "#PREFIX#one.test", true );
		firms.addDomain( other.getId(), "#PREFIX#two.test", true );
		roles.seedDefaultRolesForFirm( firm.getId() );
		roles.seedDefaultRolesForFirm( other.getId() );

		variables.owner = users.createUser( firm.getId(), "Owner", "o@#PREFIX#one.test", "demo-password-123" );
		users.assignRole( owner.getId(), roles.getRoleBySlugForFirm( "owner", firm.getId() ).getId() );
		variables.clerk = users.createUser( firm.getId(), "Clerk", "c@#PREFIX#one.test", "demo-password-123" );
		users.assignRole( clerk.getId(), roles.getRoleBySlugForFirm( "staff", firm.getId() ).getId() );
		variables.nobody = users.createUser( firm.getId(), "Nobody", "n@#PREFIX#one.test", "demo-password-123" );
		variables.otherOwner = users.createUser( other.getId(), "Other", "o@#PREFIX#two.test", "demo-password-123" );
		users.assignRole( otherOwner.getId(), roles.getRoleBySlugForFirm( "owner", other.getId() ).getId() );

		variables.ownerToken      = tokens.issue( firmId = firm.getId(), userId = owner.getId(), name = "Owner" ).getPlainToken();
		variables.clerkToken      = tokens.issue( firmId = firm.getId(), userId = clerk.getId(), name = "Clerk" ).getPlainToken();
		variables.nobodyToken     = tokens.issue( firmId = firm.getId(), userId = nobody.getId(), name = "Nobody" ).getPlainToken();
		variables.otherOwnerToken = tokens.issue( firmId = other.getId(), userId = otherOwner.getId(), name = "Other" ).getPlainToken();

		variables.ownerUser = { id : owner.getId(), name : "Owner" };

		variables.ownerStaff = staffRecords.insert( firm.getId(), { firstName : "Olivia", lastName : "Owner", status : "active", isFeeEarner : true, userId : owner.getId() } );
		variables.clerkStaff = staffRecords.insert( firm.getId(), { firstName : "Casey", lastName : "Clerk", status : "active", isFeeEarner : true, userId : clerk.getId() } );
		variables.theirStaff = staffRecords.insert( other.getId(), { firstName : "Tess", lastName : "Their", status : "active", isFeeEarner : true, userId : otherOwner.getId() } );

		// Rates from long ago, so a test's own dates are always covered.
		expect( call( "/api/v1/billing-rates", "POST", { staffId : clerkStaff.id, effectiveFrom : "2020-01-01", hourlyRate : "300.00" }, ownerToken ).status ).toBe( 201 );
		expect( call( "/api/v1/billing-rates", "POST", { staffId : ownerStaff.id, effectiveFrom : "2020-01-01", hourlyRate : "500" }, ownerToken ).status ).toBe( 201 );
	}

	function afterAll(){
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "Billing", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			describe( "costs: rates, rules, estimates, disclosures and agreements", function(){

				it( "sets rates from a date, and only with the rates permission", function(){
					expect( call( "/api/v1/billing-rates", "POST", { staffId : clerkStaff.id, effectiveFrom : "2020-06-01", hourlyRate : "1" }, clerkToken ).status ).toBe( 403 );

					// The same person and day twice is a conflict, not a second rate.
					expect( call( "/api/v1/billing-rates", "POST", { staffId : clerkStaff.id, effectiveFrom : "2020-01-01", hourlyRate : "310" }, ownerToken ).status ).toBe( 409 );

					var bad = call( "/api/v1/billing-rates", "POST", { staffId : clerkStaff.id, effectiveFrom : "2020-02-01", hourlyRate : "12.345" }, ownerToken );

					expect( bad.status ).toBe( 422 );
					expect( bad.body.error.fieldErrors ).toHaveKey( "hourlyRate" );

					// Another firm's staff member is not one of ours.
					expect( call( "/api/v1/billing-rates", "POST", { staffId : theirStaff.id, effectiveFrom : "2020-02-01", hourlyRate : "10" }, ownerToken ).status ).toBe( 422 );

					var listed = call( "/api/v1/billing-rates", "GET", { staffId : clerkStaff.id }, clerkToken );

					expect( listed.status ).toBe( 200 );

					// Another test adds a later rate; this one is the rate from 2020-01-01.
					var first = listed.body.data.filter( ( rate ) => rate.effectiveFrom == "2020-01-01" );

					expect( first.len() ).toBe( 1 );
					expect( first[ 1 ].hourlyRate ).toBe( "300.00" );
					expect( first[ 1 ].staffName ).toBe( "Casey Clerk" );
				} );

				it( "numbers estimates, and signs one agreement at a time", function(){
					var matter = openMatter( "Esther Estimate", "Estimate test" );

					var first  = call( "/api/v1/cost-estimates", "POST", { matterId : matter.id, amountExGst : "5000", basis : "Advice and one letter." }, clerkToken );
					var second = call( "/api/v1/cost-estimates", "POST", { matterId : matter.id, amountExGst : "7500.50", basis : "Revised after the reply." }, clerkToken );

					expect( first.status ).toBe( 201, serializeJSON( first.body ) );
					expect( first.body.data.versionNumber ).toBe( 1 );
					expect( second.body.data.versionNumber ).toBe( 2 );
					expect( second.body.data.amountExGst ).toBe( "7500.50" );

					var disclosed = call(
						"/api/v1/cost-disclosures",
						"POST",
						{ matterId : matter.id, disclosedOn : "2020-03-02", disclosureMethod : "email", recipientName : "Esther Estimate", costEstimateId : second.body.data.id },
						clerkToken
					);

					expect( disclosed.status ).toBe( 201, serializeJSON( disclosed.body ) );
					expect( call( "/api/v1/cost-disclosures", "GET", { matterId : matter.id }, clerkToken ).body.data.len() ).toBe( 1 );

					var draft = call( "/api/v1/cost-agreements", "POST", { matterId : matter.id, title : "Costs agreement" }, clerkToken ).body.data;
					var noVersion = call( "/api/v1/cost-agreements/#draft.id#/sign", "POST", { signedOn : "2020-03-03", signedByName : "Esther Estimate" }, clerkToken );

					expect( noVersion.status ).toBe( 422 );

					var signed = call( "/api/v1/cost-agreements/#draft.id#/sign", "POST", { signedOn : "2020-03-03", signedByName : "Esther Estimate", version : draft.version }, clerkToken );

					expect( signed.status ).toBe( 200, serializeJSON( signed.body ) );
					expect( signed.body.data.status ).toBe( "signed" );

					// Signed is final.
					expect( call( "/api/v1/cost-agreements/#draft.id#", "PATCH", { title : "Changed" }, clerkToken ).status ).toBe( 422 );

					var next      = call( "/api/v1/cost-agreements", "POST", { matterId : matter.id, title : "Varied agreement" }, clerkToken ).body.data;
					var nextSigned = call( "/api/v1/cost-agreements/#next.id#/sign", "POST", { signedOn : "2020-04-01", signedByName : "Esther Estimate", version : next.version }, clerkToken );

					expect( nextSigned.body.data.versionNumber ).toBe( 2 );
					expect( call( "/api/v1/cost-agreements/#draft.id#", "GET", {}, clerkToken ).body.data.status ).toBe( "superseded" );

					var summary = call( "/api/v1/matter-billing/#matter.id#", "GET", {}, clerkToken );

					expect( summary.status ).toBe( 200, serializeJSON( summary.body ) );
					expect( summary.body.data.estimate.versionNumber ).toBe( 2 );
					expect( summary.body.data.agreement.id ).toBe( next.id );
				} );

			} );

			describe( "time", function(){

				it( "prices time when it is recorded, and a later rate does not change it", function(){
					var matter = openMatter( "Rhea Rate", "Rate test" );
					var made   = recordTime( matter.id, 14, "2020-06-01", clerkToken );

					// 14 minutes in six-minute units is 18; at $300 an hour, $90.
					expect( made.chargeableMinutes ).toBe( 18 );
					expect( made.hourlyRate ).toBe( "300.00" );
					expect( made.amount ).toBe( "90.00" );
					expect( made.chargeBasis ).toBe( "hourly" );
					expect( made.billingState ).toBe( "unbilled" );
					expect( made.staffName ).toBe( "Casey Clerk" );

					// A new rate from before that day.
					expect( call( "/api/v1/billing-rates", "POST", { staffId : clerkStaff.id, effectiveFrom : "2020-05-01", hourlyRate : "400" }, ownerToken ).status ).toBe( 201 );

					expect( call( "/api/v1/time-entries/#made.id#", "GET", {}, clerkToken ).body.data.amount ).toBe( "90.00" );
					expect( recordTime( matter.id, 6, "2020-06-01", clerkToken ).amount ).toBe( "40.00" );

					// The matter's own rule: ten-minute units at a matter rate.
					expect( call( "/api/v1/charging-rules", "POST", { matterId : matter.id, effectiveFrom : "2020-07-01", basis : "hourly", billingUnitMinutes : 10, hourlyRate : "120" }, clerkToken ).status ).toBe( 201 );

					var ruled = recordTime( matter.id, 11, "2020-07-02", clerkToken );

					expect( ruled.chargeableMinutes ).toBe( 20 );
					expect( ruled.amount ).toBe( "40.00" );
				} );

				it( "refuses time with no rate, in the future, or on a matter the user cannot see", function(){
					var matter = openMatter( "Nora Norate", "No rate test" );
					var nobodysStaff = staffRecords.insert( firm.getId(), { firstName : "Nico", lastName : "Norate", status : "active" } );
					var noRate = call( "/api/v1/time-entries", "POST", { matterId : matter.id, durationMinutes : 6, description : "Call", staffId : nobodysStaff.id, workDate : "2020-06-01" }, clerkToken );

					expect( noRate.status ).toBe( 422 );
					expect( noRate.body.error.fieldErrors ).toHaveKey( "staffId" );

					// Recorded as not chargeable, it needs no rate.
					var free = call( "/api/v1/time-entries", "POST", { matterId : matter.id, durationMinutes : 6, description : "Call", staffId : nobodysStaff.id, workDate : "2020-06-01", chargeable : false }, clerkToken );

					expect( free.status ).toBe( 201, serializeJSON( free.body ) );
					expect( free.body.data.chargeBasis ).toBe( "no_charge" );
					expect( free.body.data.amount ).toBe( "0.00" );

					var future = call( "/api/v1/time-entries", "POST", { matterId : matter.id, durationMinutes : 6, description : "Call", workDate : "2099-01-01" }, clerkToken );

					expect( future.status ).toBe( 422 );
					expect( future.body.error.fieldErrors ).toHaveKey( "workDate" );

					expect( call( "/api/v1/time-entries", "GET", {}, nobodyToken ).status ).toBe( 403 );

					var walled = recordTime( matter.id, 6, "2020-06-01", clerkToken );

					expect( call( "/api/v1/matter-access", "POST", { matterId : matter.id, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBe( 201 );
					expect( call( "/api/v1/time-entries/#walled.id#", "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/time-entries", "GET", { matterId : matter.id }, clerkToken ).body.data.len() ).toBe( 0 );
					expect( call( "/api/v1/time-entries", "POST", { matterId : matter.id, durationMinutes : 6, description : "Call" }, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/time-entries/#walled.id#/writeoff", "POST", { reason : "No" }, clerkToken ).status ).toBe( 404 );
				} );

				it( "charges nothing for time on a fixed fee, and adjusts and writes off only unbilled time", function(){
					var matter = openMatter( "Fifi Fixed", "Fixed fee test" );

					expect( call( "/api/v1/charging-rules", "POST", { matterId : matter.id, effectiveFrom : "2020-01-01", basis : "fixed_fee", fixedFeeAmount : "1500" }, clerkToken ).status ).toBe( 201 );

					var fixed = recordTime( matter.id, 60, "2020-06-01", clerkToken );

					expect( fixed.chargeBasis ).toBe( "fixed_fee" );
					expect( fixed.amount ).toBe( "0.00" );
					expect( call( "/api/v1/time-entries/#fixed.id#/adjust", "POST", { amountChange : "10", reason : "Up", version : fixed.version }, clerkToken ).status ).toBe( 422 );

					var hourly = openMatter( "Hal Hourly", "Adjust test" );
					var entry  = recordTime( hourly.id, 30, "2020-04-01", clerkToken );

					expect( call( "/api/v1/time-entries/#entry.id#/adjust", "POST", { amountChange : "-10", reason : "Too long" }, clerkToken ).status ).toBe( 422 );

					var down = call( "/api/v1/time-entries/#entry.id#/adjust", "POST", { amountChange : "-50.00", reason : "Took too long", version : entry.version }, clerkToken );

					expect( down.status ).toBe( 200, serializeJSON( down.body ) );
					expect( down.body.data.billableAmount ).toBe( "100.00" );
					expect( down.body.data.adjustments.len() ).toBe( 1 );

					// The same screen again is stale, not a second write-down.
					expect( call( "/api/v1/time-entries/#entry.id#/adjust", "POST", { amountChange : "-50.00", reason : "Again", version : entry.version }, clerkToken ).status ).toBe( 409 );

					var tooFar = call( "/api/v1/time-entries/#entry.id#/adjust", "POST", { amountChange : "-100000", reason : "All", version : down.body.data.version }, clerkToken );

					expect( tooFar.status ).toBe( 422 );

					// Adjusted, its minutes and rate cannot change.
					expect( call( "/api/v1/time-entries/#entry.id#", "PATCH", { durationMinutes : 12 }, clerkToken ).status ).toBe( 422 );

					var gone = call( "/api/v1/time-entries/#entry.id#/writeoff", "POST", { reason : "Duplicate" }, clerkToken );

					expect( gone.status ).toBe( 200 );
					expect( gone.body.data.billingState ).toBe( "written_off" );
					expect( call( "/api/v1/time-entries/#entry.id#", "PATCH", { description : "Back" }, clerkToken ).status ).toBe( 422 );
				} );

				it( "runs one timer per person and turns it into a time entry", function(){
					var matter = openMatter( "Tim Timer", "Timer test" );
					var started = call( "/api/v1/timers", "POST", { matterId : matter.id, description : "Drafting" }, clerkToken );

					expect( started.status ).toBe( 201, serializeJSON( started.body ) );
					expect( call( "/api/v1/timers", "POST", { matterId : matter.id }, clerkToken ).status ).toBe( 409 );
					expect( call( "/api/v1/timers", "GET", {}, clerkToken ).body.data.id ).toBe( started.body.data.id );

					// Someone else's timer is not theirs to stop.
					expect( call( "/api/v1/timers/#started.body.data.id#/stop", "POST", {}, ownerToken ).status ).toBe( 404 );

					var stopped = call( "/api/v1/timers/#started.body.data.id#/stop", "POST", {}, clerkToken );

					expect( stopped.status ).toBe( 201, serializeJSON( stopped.body ) );
					expect( stopped.body.data.durationMinutes ).toBe( 1 );
					expect( stopped.body.data.description ).toBe( "Drafting" );
					expect( stopped.body.data.actualSeconds ).toBeGTE( 1 );
					expect( call( "/api/v1/timers/#started.body.data.id#/stop", "POST", {}, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/timers", "GET", {}, clerkToken ).body.data ).toBeEmpty();
				} );

			} );

			describe( "disbursements", function(){

				it( "works out GST, and never bills one the trust account or the client paid", function(){
					var matter = openMatter( "Dora Disburse", "Disbursement test" );
					var search = call( "/api/v1/disbursements", "POST", { matterId : matter.id, incurredOn : "2020-06-01", description : "Title search", amountExGst : "100", paidFrom : "firm" }, clerkToken );

					expect( search.status ).toBe( 201, serializeJSON( search.body ) );
					expect( search.body.data.gstAmount ).toBe( "10.00" );
					expect( search.body.data.billingState ).toBe( "unbilled" );

					var filing = call( "/api/v1/disbursements", "POST", { matterId : matter.id, incurredOn : "2020-06-02", description : "Filing fee", amountExGst : "350", taxCode : "gst_free", paidFrom : "trust" }, clerkToken );

					expect( filing.body.data.gstAmount ).toBe( "0.00" );
					expect( filing.body.data.billingState ).toBe( "not_billable" );

					expect( call( "/api/v1/disbursements", "POST", { matterId : matter.id, incurredOn : "2020-06-02", description : "X", amountExGst : "10", taxCode : "gst_free", gstAmount : "1", paidFrom : "firm" }, clerkToken ).status ).toBe( 422 );

					var invoice = call( "/api/v1/invoices", "POST", { matterId : matter.id, includeUnbilled : true }, clerkToken ).body.data;

					// Only the firm-paid one came on.
					expect( invoice.lines.len() ).toBe( 1 );
					expect( invoice.lines[ 1 ].disbursementId ).toBe( search.body.data.id );

					var trustPaid = call( "/api/v1/invoices/#invoice.id#/charge", "POST", { disbursementIds : [ filing.body.data.id ] }, clerkToken );

					expect( trustPaid.status ).toBe( 422 );
					expect( trustPaid.body.error.message ).toInclude( "trust" );
				} );

			} );

			describe( "invoices", function(){

				it( "reserves charges on a draft so no second invoice can take them", function(){
					var matter = openMatter( "Rory Reserve", "Reserve test" );
					var entry  = recordTime( matter.id, 60, "2020-06-01", clerkToken );
					var first  = call( "/api/v1/invoices", "POST", { matterId : matter.id }, clerkToken ).body.data;
					var second = call( "/api/v1/invoices", "POST", { matterId : matter.id }, clerkToken ).body.data;

					expect( first.billToName ).toBe( "Rory Reserve" );

					var taken = call( "/api/v1/invoices/#first.id#/charge", "POST", { timeEntryIds : [ entry.id ] }, clerkToken );

					expect( taken.status ).toBe( 200, serializeJSON( taken.body ) );
					expect( taken.body.data.lines[ 1 ].timeEntryId ).toBe( entry.id );
					expect( call( "/api/v1/time-entries/#entry.id#", "GET", {}, clerkToken ).body.data.billingState ).toBe( "reserved" );

					var again = call( "/api/v1/invoices/#second.id#/charge", "POST", { timeEntryIds : [ entry.id ] }, clerkToken );

					expect( again.status ).toBe( 409 );
					expect( call( "/api/v1/invoices/#second.id#", "GET", {}, clerkToken ).body.data.lines.len() ).toBe( 0 );

					// The database holds the line too, whatever the timing.
					expect( () => timeLinks.insert( firm.getId(), { invoiceId : second.id, invoiceLineId : taken.body.data.lines[ 1 ].id, timeEntryId : entry.id, amount : "1.00" } ) )
						.toThrow( "Records.AlreadyExists" );

					// A reserved entry cannot change under the draft.
					expect( call( "/api/v1/time-entries/#entry.id#", "PATCH", { description : "Changed" }, clerkToken ).status ).toBe( 422 );

					// Discarding the draft frees it for the other.
					expect( call( "/api/v1/invoices/#first.id#", "DELETE", {}, clerkToken ).status ).toBe( 204 );
					expect( call( "/api/v1/invoices/#second.id#/charge", "POST", { timeEntryIds : [ entry.id ] }, clerkToken ).status ).toBe( 200 );
				} );

				it( "issues once, with its number and totals fixed, and repeats the same answer for the same key", function(){
					var matter = openMatter( "Ivy Issue", "Issue test" );

					recordTime( matter.id, 60, "2020-04-01", clerkToken );

					var draft = call( "/api/v1/invoices", "POST", { matterId : matter.id, includeUnbilled : true }, clerkToken ).body.data;
					var fee   = call( "/api/v1/invoices/#draft.id#/line", "POST", { description : "Fixed fee for the lease review", amountExGst : "200" }, clerkToken );

					expect( fee.status ).toBe( 200, serializeJSON( fee.body ) );
					expect( fee.body.data.subtotalExGst ).toBe( "500.00" );
					expect( fee.body.data.gstTotal ).toBe( "50.00" );
					expect( fee.body.data.total ).toBe( "550.00" );

					// Staff prepare, they do not issue.
					expect( call( "/api/v1/invoices/#draft.id#/issue", "POST", { version : fee.body.data.version }, clerkToken ).status ).toBe( 403 );

					// The issuer must have seen the invoice as it is.
					var numberBefore = issuedCount();

					expect( call( "/api/v1/invoices/#draft.id#/issue", "POST", { version : draft.version }, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 409 );

					// Without an Idempotency-Key it is refused before anything happens.
					var keyless = call( "/api/v1/invoices/#draft.id#/issue", "POST", { version : fee.body.data.version }, ownerToken );

					expect( keyless.status ).toBe( 422 );
					expect( keyless.body.error.fieldErrors ).toHaveKey( "idempotencyKey" );

					// Neither refusal used up an invoice number.
					expect( issuedCount() ).toBe( numberBefore );

					var key    = createUUID();
					var issued = call( "/api/v1/invoices/#draft.id#/issue", "POST", { version : fee.body.data.version }, ownerToken, "#PREFIX#one.test", key );

					expect( issued.status ).toBe( 200, serializeJSON( issued.body ) );
					expect( issued.body.data.status ).toBe( "issued" );
					expect( issued.body.data.invoiceNumber ).toMatch( "^INV[0-9]{6}$" );
					expect( issued.body.data.total ).toBe( "550.00" );
					expect( issued.body.data.outstanding ).toBe( "550.00" );
					expect( len( issued.body.data.dueOn ) ).toBe( 10 );

					var repeat = call( "/api/v1/invoices/#draft.id#/issue", "POST", { version : fee.body.data.version }, ownerToken, "#PREFIX#one.test", key );

					expect( repeat.status ).toBe( 200 );
					expect( repeat.body.data.invoiceNumber ).toBe( issued.body.data.invoiceNumber );

					// With another key, it is a second issue, and refused; a key differing only in case is another key.
					expect( call( "/api/v1/invoices/#draft.id#/issue", "POST", { version : issued.body.data.version }, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 409 );
					expect( call( "/api/v1/invoices/#draft.id#/issue", "POST", { version : issued.body.data.version }, ownerToken, "#PREFIX#one.test", lCase( key ) ).status ).toBe( 409 );

					// Nothing on it changes, and it is never deleted.
					expect( call( "/api/v1/invoices/#draft.id#/line", "POST", { description : "More", amountExGst : "1" }, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/invoices/#draft.id#/dropline", "POST", { lineId : issued.body.data.lines[ 1 ].id }, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/invoices/#draft.id#", "PATCH", { notes : "x" }, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/invoices/#draft.id#", "DELETE", {}, clerkToken ).status ).toBe( 422 );

					var billed = call( "/api/v1/time-entries", "GET", { matterId : matter.id }, clerkToken ).body.data;

					expect( billed[ 1 ].billingState ).toBe( "billed" );
					expect( billed[ 1 ].invoiceNumber ).toBe( issued.body.data.invoiceNumber );

					// An empty draft has nothing to issue.
					var empty = call( "/api/v1/invoices", "POST", { matterId : matter.id }, clerkToken ).body.data;

					expect( call( "/api/v1/invoices/#empty.id#/issue", "POST", { version : empty.version }, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 422 );
				} );

				it( "credits an issued invoice up to what it still owes", function(){
					var invoice = issuedInvoice( "Cora Credit", 60 );

					expect( call( "/api/v1/invoices/#invoice.id#/credit", "POST", { amount : "1000", reason : "Too much" }, ownerToken ).status ).toBe( 422 );
					expect( call( "/api/v1/invoices/#invoice.id#/credit", "POST", { amount : "55", reason : "Courtesy" }, clerkToken ).status ).toBe( 403 );

					var credited = call( "/api/v1/invoices/#invoice.id#/credit", "POST", { amount : "55", reason : "Courtesy discount" }, ownerToken );

					expect( credited.status ).toBe( 201, serializeJSON( credited.body ) );
					expect( credited.body.data.credited ).toBe( "55.00" );
					expect( credited.body.data.outstanding ).toBe( "275.00" );
					expect( credited.body.data.creditNotes[ 1 ].creditNumber ).toMatch( "^CN[0-9]{6}$" );
					// GST in the same proportion as the invoice: 30 of 330.
					expect( credited.body.data.creditNotes[ 1 ].gstAmount ).toBe( "5.00" );
					// The invoice itself is as issued.
					expect( credited.body.data.total ).toBe( "330.00" );
				} );

			} );

			describe( "choosing what goes on a bill", function(){

				it( "drafts only the chosen work, and leaves the rest unbilled", function(){
					var matter = openMatter( "Cora Choose", "Choose test" );
					var wanted = recordTime( matter.id, 60, "2020-04-01", clerkToken );
					var later  = recordTime( matter.id, 30, "2020-04-02", clerkToken );
					var outlay = call( "/api/v1/disbursements", "POST", { matterId : matter.id, incurredOn : "2020-04-01", description : "Search", amountExGst : "20", paidFrom : "firm" }, clerkToken ).body.data;
					var draft  = call( "/api/v1/invoices", "POST", { matterId : matter.id, timeEntryIds : [ wanted.id ], disbursementIds : [ outlay.id ] }, clerkToken );

					expect( draft.status ).toBe( 201, serializeJSON( draft.body ) );
					expect( draft.body.data.lines.len() ).toBe( 2 );
					expect( draft.body.data.subtotalExGst ).toBe( "320.00" );
					expect( call( "/api/v1/time-entries/#later.id#", "GET", {}, clerkToken ).body.data.billingState ).toBe( "unbilled" );
				} );

				it( "makes no draft at all when one of the chosen charges cannot be billed", function(){
					var matter = openMatter( "Dina Denied", "Denied test" );
					var other  = openMatter( "Olga Elsewhere", "Another matter" );
					var fine   = recordTime( matter.id, 60, "2020-04-01", clerkToken );
					var wrong  = recordTime( other.id, 60, "2020-04-01", clerkToken );

					expect( call( "/api/v1/invoices", "POST", { matterId : matter.id, timeEntryIds : [ fine.id, wrong.id ] }, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/invoices", "GET", { matterId : matter.id }, clerkToken ).body.meta.total ).toBe( 0 );
					expect( call( "/api/v1/time-entries/#fine.id#", "GET", {}, clerkToken ).body.data.billingState ).toBe( "unbilled" );
				} );

			} );

			describe( "the invoice as a PDF, and emailing it", function(){

				beforeEach( function(){
					variables.mailMock = createEmptyMock( "core.models.mail.MailService" ).$( "send", "sent" ).$( "canSend", true );
					invoiceDelivery.$property( propertyName = "mail", mock = mailMock );
					// What is printed is read from the page given to the renderer. Rendering itself has its own test.
					variables.pdfMock = createEmptyMock( "documents.models.PdfWriter" ).$( "render", charsetDecode( "%PDF- a stand-in", "utf-8" ) );
					invoiceDelivery.$property( propertyName = "pdfWriter", mock = pdfMock );
				} );

				afterEach( function(){
					invoiceDelivery.$property( propertyName = "mail", mock = getInstance( "MailService@core" ) );
					invoiceDelivery.$property( propertyName = "pdfWriter", mock = getInstance( "PdfWriter@documents" ) );
				} );

				it( "prints the firm's details, and only someone who manages firm settings sets them", function(){
					var before = call( "/api/v1/invoice-settings", "GET", {}, clerkToken ).body.data;

					expect( call( "/api/v1/invoice-settings", "PATCH", { paymentDetails : "Pay me instead", version : before.version }, clerkToken ).status ).toBe( 403 );

					var badAbn = call( "/api/v1/invoice-settings", "PATCH", { abn : "12 345 678 901", version : before.version }, ownerToken );

					expect( badAbn.status ).toBe( 422 );
					expect( badAbn.body.error.fieldErrors ).toHaveKey( "abn" );

					// The Australian Taxation Office's own published ABN, as a valid number.
					var saved = call(
						"/api/v1/invoice-settings",
						"PATCH",
						{ legalName : "Billing One Pty Ltd", abn : "51 824 753 556", heading : "Tax invoice", paymentDetails : "BSB 000-000#chr( 10 )#Account 1234", version : before.version },
						ownerToken
					);

					expect( saved.status ).toBe( 200, serializeJSON( saved.body ) );
					expect( saved.body.data.abn ).toBe( "51824753556" );
					expect( call( "/api/v1/invoice-settings", "PATCH", { heading : "x", version : before.version }, ownerToken ).status ).toBe( 409 );

					// The other firm still has none of it.
					expect( call( "/api/v1/invoice-settings", "GET", {}, otherOwnerToken, "#PREFIX#two.test" ).body.data.paymentDetails ).toBe( "" );

					var text = printed( issuedInvoice( "Pip Printed", 60 ).id );

					expect( text ).toInclude( "Billing One Pty Ltd" );
					expect( text ).toInclude( "51 824 753 556" );
					expect( text ).toInclude( "Tax invoice" );
					expect( text ).toInclude( "Pip Printed" );
					expect( text ).toInclude( "Account 1234" );
					expect( text ).toInclude( "$330.00" );
				} );

				it( "says a draft is a draft, and does not say how to pay it", function(){
					var matter = openMatter( "Dot Draft", "Draft <b>test</b>" );
					var draft  = call( "/api/v1/invoices", "POST", { matterId : matter.id }, clerkToken ).body.data;
					var text   = printed( draft.id );

					expect( text ).toInclude( "Draft invoice" );
					expect( text ).notToInclude( "How to pay" );
					// A title is text, never markup.
					expect( text ).notToInclude( "<b>test" );
					expect( text ).toInclude( "&lt;b&gt;test" );

					expect( call( "/api/v1/invoice-email-drafts/#draft.id#", "GET", {}, ownerToken ).status ).toBe( 422 );
					expect( emailIt( draft.id, createUUID() ).status ).toBe( 422 );
					expect( mailMock.$count( "send" ) ).toBe( 0 );
				} );

				it( "serves a real PDF over the API", function(){
					invoiceDelivery.$property( propertyName = "pdfWriter", mock = getInstance( "PdfWriter@documents" ) );

					var invoice = issuedInvoice( "Una Upload", 60 );
					var bytes   = invoiceDelivery.pdf( firm.getId(), ownerUser, invoice.id ).bytes;

					expect( left( charsetEncode( bytes, "iso-8859-1" ), 5 ) ).toBe( "%PDF-" );

					// More than one page: a ColdFusion page footer hung here.
					var long = getInstance( "PdfWriter@documents" ).render( "<html><body>" & repeatString( "<p>Another line of work</p>", 120 ) & "</body></html>" );

					expect( arrayLen( long ) ).toBeGT( arrayLen( bytes ) );

					var res = call( "/api/v1/invoice-pdfs/#invoice.id#", "GET", {}, clerkToken );

					expect( res.status ).toBe( 200 );
					expect( call( "/api/v1/invoice-pdfs/#invoice.id#", "GET", {}, nobodyToken ).status ).toBe( 403 );
					expect( call( "/api/v1/invoice-pdfs/#invoice.id#", "GET", {}, otherOwnerToken, "#PREFIX#two.test" ).status ).toBe( 404 );
				} );

				it( "emails an issued invoice once per key, keeps the PDF, and says so on the matter", function(){
					var invoice = issuedInvoice( "Eve Emailed", 60 );
					var contact = queryExecute(
						"SELECT cl.contact_id FROM clients cl WHERE cl.id = :id",
						{ id : { value : invoice.billToClientId, cfsqltype : "cf_sql_bigint" } }
					).contact_id;

					var addresses = [
						{ kind : "work", email : "eve.work@example.test", isPrimary : false },
						{ kind : "personal", email : "eve@example.test", isPrimary : true }
					];

					emailAddresses.replaceFor( firm.getId(), contact, addresses );

					var draft = call( "/api/v1/invoice-email-drafts/#invoice.id#", "GET", {}, ownerToken ).body.data;

					expect( draft.to ).toBe( "eve@example.test" );
					expect( draft.subject ).toInclude( invoice.invoiceNumber );
					expect( draft.body ).toInclude( "$330.00" );

					// Staff prepare, they do not send.
					expect( emailIt( invoice.id, createUUID(), {}, clerkToken ).status ).toBe( 403 );
					expect( emailIt( invoice.id, "" ).status ).toBe( 422 );
					expect( mailMock.$count( "send" ) ).toBe( 0 );

					var key  = createUUID();
					var sent = emailIt( invoice.id, key );

					expect( sent.status ).toBe( 201, serializeJSON( sent.body ) );
					expect( sent.body.data.status ).toBe( "sent" );
					expect( sent.body.data ).notToHaveKey( "sendKey" );

					var again = emailIt( invoice.id, key );

					expect( again.status ).toBe( 200 );
					expect( again.body.data.id ).toBe( sent.body.data.id );
					expect( mailMock.$count( "send" ) ).toBe( 1 );
					expect( logged( "invoice_email", sent.body.data.id ) ).toBe( 1 );

					var mailed = mailMock.$callLog().send[ 1 ];

					expect( mailed.to ).toBe( "eve@example.test" );
					expect( mailed.replyTo ).toBe( "o@#PREFIX#one.test" );
					expect( mailed.attachments.len() ).toBe( 1 );
					expect( mailed.attachments[ 1 ].name ).toBe( "Invoice #invoice.invoiceNumber#.pdf" );

					// The copy kept is the one that went.
					var kept = invoiceDelivery.openSent( firm.getId(), ownerUser, sent.body.data.id );

					expect( hash( binaryEncode( fileReadBinary( kept.path ), "hex" ) ) ).toBe( hash( binaryEncode( mailed.attachments[ 1 ].bytes, "hex" ) ) );

					var shown = call( "/api/v1/invoices/#invoice.id#", "GET", {}, ownerToken ).body.data;

					expect( shown.emails.len() ).toBe( 1 );
					expect( shown.version ).toBe( invoice.version );
					expect( timelineOf( invoice.matterId ) ).toInclude( "emailed to eve@example.test" );

					// A key is for one invoice.
					expect( emailIt( issuedInvoice( "Nia Next", 60 ).id, key ).status ).toBe( 409 );
				} );

				it( "keeps a failed send on record, and never claims it went", function(){
					var invoice = issuedInvoice( "Fay Failed", 60 );

					mailMock.$( method = "send", throwException = true, throwType = "Mail.SendFailed", throwMessage = "The email could not be sent." );

					var failed = emailIt( invoice.id, createUUID() );

					expect( failed.status ).toBe( 201, serializeJSON( failed.body ) );
					expect( failed.body.data.status ).toBe( "failed" );
					expect( timelineOf( invoice.matterId ) ).notToInclude( "emailed" );
				} );

				it( "sends nothing when an address is wrong or email is not set up", function(){
					var invoice = issuedInvoice( "Wes Wrong", 60 );
					var bad     = emailIt( invoice.id, createUUID(), { to : "wes@example.test, not-an-address" } );

					expect( bad.status ).toBe( 422 );
					expect( bad.body.error.fieldErrors ).toHaveKey( "to" );
					expect( emailIt( invoice.id, createUUID(), { cc : "nope" } ).body.error.fieldErrors ).toHaveKey( "cc" );

					mailMock.$( "canSend", false );

					expect( emailIt( invoice.id, createUUID() ).status ).toBe( 422 );
					expect( mailMock.$count( "send" ) ).toBe( 0 );
					expect( call( "/api/v1/invoices/#invoice.id#", "GET", {}, ownerToken ).body.data.emails.len() ).toBe( 0 );
				} );

				it( "keeps emails and their PDFs inside the firm and behind the matter's wall", function(){
					var invoice = issuedInvoice( "Wyn Walled", 60 );
					var sent    = emailIt( invoice.id, createUUID() ).body.data;
					var host    = "#PREFIX#two.test";

					expect( call( "/api/v1/invoice-email-drafts/#invoice.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/invoice-email-files/#sent.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/invoices/#invoice.id#/email", "POST", { to : "x@example.test", subject : "x", body : "x" }, otherOwnerToken, host, createUUID() ).status ).toBe( 404 );
					expect( mailMock.$count( "send" ) ).toBe( 1 );

					expect( call( "/api/v1/matter-access", "POST", { matterId : invoice.matterId, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBe( 201 );

					expect( call( "/api/v1/invoice-pdfs/#invoice.id#", "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/invoice-email-files/#sent.id#", "GET", {}, clerkToken ).status ).toBe( 404 );
				} );

			} );

			describe( "payments", function(){

				it( "records a payment once per key, allocates it, and reverses it with a reason", function(){
					var invoice = issuedInvoice( "Penny Payer", 60 );
					var key     = createUUID();
					var input   = { receivedOn : "2020-06-10", amount : "300", paymentMethod : "eft", reference : "Bank ref 1", allocations : [ { invoiceId : invoice.id, amount : "200" } ] };
					var paid    = call( "/api/v1/payments", "POST", input, ownerToken, "#PREFIX#one.test", key );

					expect( paid.status ).toBe( 201, serializeJSON( paid.body ) );
					expect( paid.body.data.allocated ).toBe( "200.00" );
					expect( paid.body.data.unallocated ).toBe( "100.00" );

					var repeat = call( "/api/v1/payments", "POST", input, ownerToken, "#PREFIX#one.test", key );

					expect( repeat.status ).toBe( 200 );
					expect( repeat.body.data.id ).toBe( paid.body.data.id );
					expect( call( "/api/v1/payments", "GET", {}, ownerToken ).body.meta.total ).toBe( 1 );

					expect( call( "/api/v1/payments", "POST", input, clerkToken ).status ).toBe( 403 );

					var keyless = call( "/api/v1/payments", "POST", input, ownerToken );

					expect( keyless.status ).toBe( 422 );
					expect( keyless.body.error.fieldErrors ).toHaveKey( "idempotencyKey" );

					// Not more than is left, nor more than is owed.
					expect( call( "/api/v1/payments/#paid.body.data.id#/allocate", "POST", { invoiceId : invoice.id, amount : "150" }, ownerToken ).status ).toBe( 422 );

					var another = issuedInvoice( "Penny Second", 6 );
					var small   = call( "/api/v1/payments/#paid.body.data.id#/allocate", "POST", { invoiceId : another.id, amount : another.total }, ownerToken );

					expect( small.status ).toBe( 200, serializeJSON( small.body ) );
					expect( call( "/api/v1/invoices/#another.id#", "GET", {}, ownerToken ).body.data.outstanding ).toBe( "0.00" );
					expect( call( "/api/v1/invoices", "GET", { unpaid : true, matterId : another.matterId }, ownerToken ).body.data.len() ).toBe( 0 );

					var owing = call( "/api/v1/invoices/#invoice.id#", "GET", {}, ownerToken ).body.data;

					expect( owing.paid ).toBe( "200.00" );
					expect( owing.outstanding ).toBe( "130.00" );

					var summary = call( "/api/v1/matter-billing/#invoice.matterId#", "GET", {}, ownerToken ).body.data;

					expect( summary.billed ).toBe( "330.00" );
					expect( summary.paid ).toBe( "200.00" );
					expect( summary.outstanding ).toBe( "130.00" );

					expect( call( "/api/v1/payments/#paid.body.data.id#/reverse", "POST", { reason : "Bounced" }, ownerToken ).status ).toBe( 422 );

					var reversed = call( "/api/v1/payments/#paid.body.data.id#/reverse", "POST", { reason : "Dishonoured", version : small.body.data.version }, ownerToken );

					expect( reversed.status ).toBe( 200, serializeJSON( reversed.body ) );
					expect( reversed.body.data.status ).toBe( "reversed" );
					expect( call( "/api/v1/invoices/#invoice.id#", "GET", {}, ownerToken ).body.data.outstanding ).toBe( "330.00" );
					expect( call( "/api/v1/payments/#paid.body.data.id#/allocate", "POST", { invoiceId : invoice.id, amount : "1" }, ownerToken ).status ).toBe( 422 );
				} );

			} );

			describe( "the change log", function(){

				it( "issues, credits and takes payments only together with their log entry", function(){
					var matter = openMatter( "Lola Logged", "Logged with the posting" );

					recordTime( matter.id, 60, "2020-04-01", clerkToken );

					var draft = call( "/api/v1/invoices", "POST", { matterId : matter.id, includeUnbilled : true }, clerkToken ).body.data;
					var uri   = "/api/v1/invoices/#draft.id#";
					var key   = createUUID();

					expect( callWithoutLog( uri & "/issue", { version : draft.version }, ownerToken, key ).status ).toBe( 500 );

					var still = call( uri, "GET", {}, ownerToken ).body.data;

					expect( still.status ).toBe( "draft" );
					expect( still.version ).toBe( draft.version );

					// The same key issues it once the log can be written, and a repeat logs nothing more.
					var before = logged( "invoice", draft.id );

					expect( call( uri & "/issue", "POST", { version : draft.version }, ownerToken, "#PREFIX#one.test", key ).status ).toBe( 200 );
					expect( call( uri & "/issue", "POST", { version : draft.version }, ownerToken, "#PREFIX#one.test", key ).status ).toBe( 200 );
					expect( logged( "invoice", draft.id ) ).toBe( before + 1 );

					expect( callWithoutLog( uri & "/credit", { amount : "55", reason : "Courtesy" }, ownerToken ).status ).toBe( 500 );
					expect( call( uri, "GET", {}, ownerToken ).body.data.creditNotes ).toBeEmpty();
					expect( call( uri & "/credit", "POST", { amount : "55", reason : "Courtesy" }, ownerToken ).status ).toBe( 201 );
					expect( logged( "invoice", draft.id ) ).toBe( before + 2 );

					var count = call( "/api/v1/payments", "GET", {}, ownerToken ).body.meta.total;
					var input = { receivedOn : "2020-06-10", amount : "100", paymentMethod : "eft", allocations : [ { invoiceId : draft.id, amount : "40" } ] };

					expect( callWithoutLog( "/api/v1/payments", input, ownerToken, createUUID() ).status ).toBe( 500 );
					expect( call( "/api/v1/payments", "GET", {}, ownerToken ).body.meta.total ).toBe( count );
					expect( call( uri, "GET", {}, ownerToken ).body.data.outstanding ).toBe( "275.00" );

					structDelete( input, "allocations" );

					var paid   = call( "/api/v1/payments", "POST", input, ownerToken, "#PREFIX#one.test", createUUID() ).body.data;
					var payUri = "/api/v1/payments/#paid.id#";

					expect( logged( "payment", paid.id ) ).toBe( 1 );

					expect( callWithoutLog( payUri & "/allocate", { invoiceId : draft.id, amount : "40" }, ownerToken ).status ).toBe( 500 );
					expect( call( payUri, "GET", {}, ownerToken ).body.data.allocated ).toBe( "0.00" );

					var allocated = call( payUri & "/allocate", "POST", { invoiceId : draft.id, amount : "40" }, ownerToken );

					expect( allocated.status ).toBe( 200, serializeJSON( allocated.body ) );
					expect( logged( "payment", paid.id ) ).toBe( 2 );

					var reversal = { reason : "Dishonoured", version : allocated.body.data.version };

					expect( callWithoutLog( payUri & "/reverse", reversal, ownerToken ).status ).toBe( 500 );
					expect( call( payUri, "GET", {}, ownerToken ).body.data.status ).toBe( "received" );
					expect( call( payUri & "/reverse", "POST", reversal, ownerToken ).status ).toBe( 200 );

					var entry = changeLog.getForFirm( firm.getId(), 1, 0, "payment", paid.id )[ 1 ];

					expect( logged( "payment", paid.id ) ).toBe( 3 );
					expect( entry.getUserId() ).toBe( owner.getId() );
					expect( deserializeJSON( entry.getBeforeJson() ).status ).toBe( "received" );
					expect( deserializeJSON( entry.getAfterJson() ).status ).toBe( "reversed" );
				} );

			} );

			describe( "what clients owe", function(){

				it( "adds up exactly the invoices the unpaid list shows, and what is past due", function(){
					var money  = getInstance( "Money@billing" );
					var today  = getInstance( "Clock@billing" ).today();
					var before = owed( ownerToken );
					var late   = issuedInvoice( "Olga Owes", 60 );
					var soon   = issuedInvoice( "Sven Soon", 60 );

					// Issuing refuses a due date in the past, so age one directly.
					queryExecute( "UPDATE invoices SET due_on = '2020-05-01' WHERE id = :id", { id : late.id } );
					queryExecute( "UPDATE invoices SET due_on = :today WHERE id = :id", { id : soon.id, today : today } );

					expect( call(
						"/api/v1/payments",
						"POST",
						{ receivedOn : "2020-06-10", amount : "30", paymentMethod : "eft", payerName : "Olga Owes", allocations : [ { invoiceId : late.id, amount : "30" } ] },
						ownerToken,
						"#PREFIX#one.test",
						createUUID()
					).status ).toBe( 201 );
					expect( call( "/api/v1/invoices/#late.id#/credit", "POST", { amount : "0.10", reason : "Rounding" }, ownerToken ).status ).toBe( 201 );

					var after = owed( ownerToken );

					expect( after.today ).toBe( today );
					expect( after.count ).toBe( before.count + 2 );
					expect( after.outstanding ).toBe( money.add( before.outstanding, "629.90" ) );
					// Due today is not overdue.
					expect( after.overdueCount ).toBe( before.overdueCount + 1 );
					expect( after.overdue ).toBe( money.add( before.overdue, "299.90" ) );

					var listed = call( "/api/v1/invoices", "GET", { unpaid : true, perPage : 100 }, ownerToken ).body;

					expect( listed.meta.total ).toBe( after.count );
					expect( money.sum( listed.data.map( ( i ) => i.outstanding ) ) ).toBe( after.outstanding );
				} );

				it( "leaves out drafts, walled matters and other firms, and needs billing.view", function(){
					var money   = getInstance( "Money@billing" );
					var invoice = issuedInvoice( "Wilma Walled", 60 );
					var before  = owed( clerkToken );
					var draftOn = openMatter( "Drew Draft", "Draft totals test" );

					recordTime( draftOn.id, 60, "2020-04-01", clerkToken );
					expect( call( "/api/v1/invoices", "POST", { matterId : draftOn.id, includeUnbilled : true }, clerkToken ).status ).toBe( 201 );
					expect( owed( clerkToken ) ).toBe( before );

					var ownerSees = owed( ownerToken );

					expect( call( "/api/v1/matter-access", "POST", { matterId : invoice.matterId, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBe( 201 );
					expect( owed( clerkToken ).count ).toBe( before.count - 1 );
					expect( owed( clerkToken ).outstanding ).toBe( money.subtract( before.outstanding, "330.00" ) );
					expect( owed( ownerToken ) ).toBe( ownerSees );

					var theirs = owed( otherOwnerToken, "#PREFIX#two.test" );

					expect( theirs.count ).toBe( 0 );
					expect( theirs.outstanding ).toBe( "0.00" );
					expect( call( "/api/v1/invoice-totals", "GET", {}, nobodyToken ).status ).toBe( 403 );
					expect( call( "/api/v1/invoice-totals" ).status ).toBe( 401 );
				} );

			} );

			describe( "ethical walls", function(){

				it( "keeps a walled matter's invoices, payments and totals from the person walled off", function(){
					var invoice = issuedInvoice( "Wally Walled", 60 );
					var payment = call(
						"/api/v1/payments",
						"POST",
						{ receivedOn : "2020-06-10", amount : "50", paymentMethod : "eft", payerName : "Wally Walled", allocations : [ { invoiceId : invoice.id, amount : "50" } ] },
						ownerToken,
						"#PREFIX#one.test",
						createUUID()
					).body.data;

					expect( call( "/api/v1/payments/#payment.id#", "GET", {}, clerkToken ).status ).toBe( 200 );
					expect( call( "/api/v1/matter-access", "POST", { matterId : invoice.matterId, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBe( 201 );

					expect( call( "/api/v1/invoices/#invoice.id#", "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/invoices", "GET", { matterId : invoice.matterId }, clerkToken ).body.data.len() ).toBe( 0 );
					expect( call( "/api/v1/matter-billing/#invoice.matterId#", "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/payments/#payment.id#", "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/payments", "GET", {}, clerkToken ).body.data.filter( ( p ) => p.id == payment.id ).len() ).toBe( 0 );
					expect( call( "/api/v1/disbursements", "POST", { matterId : invoice.matterId, incurredOn : "2020-06-01", description : "x", amountExGst : "1", paidFrom : "firm" }, clerkToken ).status ).toBe( 404 );

					// The owner still sees it all.
					expect( call( "/api/v1/payments/#payment.id#", "GET", {}, ownerToken ).body.data.allocations.len() ).toBe( 1 );
				} );

				it( "refuses a write-off of time already charged on a draft", function(){
					var matter = openMatter( "Rhea Race", "Race test" );
					var entry  = recordTime( matter.id, 30, "2020-04-01", clerkToken );
					var draft  = call( "/api/v1/invoices", "POST", { matterId : matter.id }, clerkToken ).body.data;

					expect( call( "/api/v1/invoices/#draft.id#/charge", "POST", { timeEntryIds : [ entry.id ] }, clerkToken ).status ).toBe( 200 );

					// The version read before the charge no longer matches.
					expect( call( "/api/v1/time-entries/#entry.id#/writeoff", "POST", { reason : "x", version : entry.version }, clerkToken ).status ).toBeGTE( 409 );
				} );

			} );

			describe( "firm separation", function(){

				it( "keeps one firm's billing out of another's reads and writes", function(){
					var invoice = issuedInvoice( "Sam Separate", 60 );
					var entry   = recordTime( invoice.matterId, 6, "2020-06-01", clerkToken );
					var theirs  = theirMatter();
					var host    = "#PREFIX#two.test";

					expect( call( "/api/v1/invoices/#invoice.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/time-entries/#entry.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/matter-billing/#invoice.matterId#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/invoices", "GET", {}, otherOwnerToken, host ).body.data.len() ).toBe( 0 );
					expect( call( "/api/v1/time-entries", "GET", {}, otherOwnerToken, host ).body.data.len() ).toBe( 0 );
					expect( call( "/api/v1/invoices/#invoice.id#/credit", "POST", { amount : "1", reason : "x" }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/time-entries/#entry.id#/writeoff", "POST", { reason : "x" }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/cost-estimates", "POST", { matterId : invoice.matterId, amountExGst : "1", basis : "x" }, otherOwnerToken, host ).status ).toBe( 404 );

					// Their draft cannot take our time entry, nor their payment our invoice.
					var theirDraft = call( "/api/v1/invoices", "POST", { matterId : theirs.id }, otherOwnerToken, host ).body.data;

					expect( call( "/api/v1/invoices/#theirDraft.id#/charge", "POST", { timeEntryIds : [ entry.id ] }, otherOwnerToken, host ).status ).toBe( 422 );

					var theirPayment = call( "/api/v1/payments", "POST", { receivedOn : "2020-06-10", amount : "10", paymentMethod : "cash" }, otherOwnerToken, host, createUUID() ).body.data;

					expect( call( "/api/v1/payments/#theirPayment.id#/allocate", "POST", { invoiceId : invoice.id, amount : "1" }, otherOwnerToken, host ).status ).toBe( 422 );
					expect( call( "/api/v1/payments/#theirPayment.id#", "GET", {}, ownerToken ).status ).toBe( 404 );
					expect( call( "/api/v1/payments", "GET", {}, otherOwnerToken, host ).body.meta.total ).toBe( 1 );

					// Their reversal, our payment.
					var ourPayment = call( "/api/v1/payments", "POST", { receivedOn : "2020-06-10", amount : "5", paymentMethod : "cash" }, ownerToken, "#PREFIX#one.test", createUUID() ).body.data;

					expect( call( "/api/v1/payments/#ourPayment.id#/reverse", "POST", { reason : "x", version : ourPayment.version }, otherOwnerToken, host ).status ).toBe( 404 );

					// Disbursements, costs, rules and timers.
					var outlay = call( "/api/v1/disbursements", "POST", { matterId : invoice.matterId, incurredOn : "2020-06-01", description : "Search", amountExGst : "10", paidFrom : "firm" }, clerkToken ).body.data;
					var agreement = call( "/api/v1/cost-agreements", "POST", { matterId : invoice.matterId, title : "Agreement" }, clerkToken ).body.data;

					expect( call( "/api/v1/disbursements/#outlay.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/disbursements/#outlay.id#", "PATCH", { description : "x", version : outlay.version }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/disbursements/#outlay.id#/writeoff", "POST", { reason : "x", version : outlay.version }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/disbursements", "GET", {}, otherOwnerToken, host ).body.data.len() ).toBe( 0 );
					expect( call( "/api/v1/cost-agreements/#agreement.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/cost-agreements/#agreement.id#/sign", "POST", { signedOn : "2020-06-01", signedByName : "x", version : agreement.version }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/cost-agreements", "GET", { matterId : invoice.matterId }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/charging-rules", "GET", { matterId : invoice.matterId }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/charging-rules", "POST", { matterId : invoice.matterId, effectiveFrom : "2020-01-01", basis : "no_charge" }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/billing-rates", "GET", {}, otherOwnerToken, host ).body.data.filter( ( rate ) => rate.staffId == clerkStaff.id ).len() ).toBe( 0 );

					var ourTimer = call( "/api/v1/timers", "POST", { matterId : invoice.matterId, description : "Reading" }, clerkToken ).body.data;

					expect( call( "/api/v1/timers/#ourTimer.id#/stop", "POST", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/timers/#ourTimer.id#/stop", "POST", {}, clerkToken ).status ).toBe( 201 );

					// Our draft cannot bill their client, nor their draft be issued or changed by us.
					var ourDraft = call( "/api/v1/invoices", "POST", { matterId : invoice.matterId }, clerkToken ).body.data;
					var theirLine = call( "/api/v1/invoices/#theirDraft.id#/line", "POST", { description : "Fee", amountExGst : "10" }, otherOwnerToken, host ).body.data;

					expect( call( "/api/v1/invoices/#ourDraft.id#", "PATCH", { billToClientId : theirLine.billToClientId, version : ourDraft.version }, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/invoices/#theirDraft.id#/dropline", "POST", { lineId : theirLine.lines[ 1 ].id }, ownerToken ).status ).toBe( 404 );
					expect( call( "/api/v1/invoices/#theirDraft.id#/issue", "POST", { version : theirLine.version }, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 404 );

					// Nor can their time go on our matter, as theirs or as ours.
					expect( call( "/api/v1/time-entries", "POST", { matterId : invoice.matterId, durationMinutes : 6, description : "x" }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/time-entries", "POST", { matterId : theirs.id, durationMinutes : 6, description : "x", staffId : theirStaff.id }, ownerToken ).status ).toBe( 404 );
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

	private struct function recordTime( required numeric matterId, required numeric minutes, required string workDate, required string token ){
		var res = call( "/api/v1/time-entries", "POST", { matterId : arguments.matterId, durationMinutes : arguments.minutes, description : "Work", workDate : arguments.workDate }, arguments.token );

		expect( res.status ).toBe( 201, serializeJSON( res.body ) );

		return res.body.data;
	}

	private struct function owed( required string token, string host = "#PREFIX#one.test" ){
		var res = call( "/api/v1/invoice-totals", "GET", {}, arguments.token, arguments.host );

		expect( res.status ).toBe( 200, serializeJSON( res.body ) );

		return res.body.data;
	}

	private struct function emailIt( required numeric invoiceId, required string key, struct changes = {}, string token = variables.ownerToken ){
		var params = { to : "eve@example.test", subject : "Your invoice", body : "Attached." };

		params.append( arguments.changes );

		return call( "/api/v1/invoices/#arguments.invoiceId#/email", "POST", params, arguments.token, "#PREFIX#one.test", arguments.key );
	}

	/** The page last given to the PDF renderer for this invoice. */
	private string function printed( required numeric invoiceId ){
		invoiceDelivery.pdf( firm.getId(), ownerUser, arguments.invoiceId );

		var calls = pdfMock.$callLog().render;

		var latest = calls[ calls.len() ];

		return latest[ 1 ];
	}

	private string function timelineOf( required numeric matterId ){
		var events = queryExecute(
			"SELECT summary FROM matter_events WHERE matter_id = :id",
			{ id : { value : arguments.matterId, cfsqltype : "cf_sql_bigint" } }
		);

		return valueArray( events, "summary" ).toList( "|" );
	}

	/** An issued invoice for the clerk's time: 60 minutes at $300 is $300 plus $30 GST. */
	private struct function issuedInvoice( required string clientName, required numeric minutes ){
		var matter = openMatter( arguments.clientName, "Invoice for " & arguments.clientName );

		// Before the $400 rate the time tests add from May 2020.
		recordTime( matter.id, arguments.minutes, "2020-04-01", clerkToken );

		var draft  = call( "/api/v1/invoices", "POST", { matterId : matter.id, includeUnbilled : true }, clerkToken ).body.data;
		var issued = call( "/api/v1/invoices/#draft.id#/issue", "POST", { version : draft.version }, ownerToken, "#PREFIX#one.test", createUUID() );

		expect( issued.status ).toBe( 200, serializeJSON( issued.body ) );

		return issued.body.data;
	}

	/** How many invoices the first firm has issued: the invoice sequence moves only on a successful issue. */
	private numeric function issuedCount(){
		return val( queryExecute(
			"SELECT next_value FROM number_sequences WHERE firm_id = :firmId AND sequence_key = 'invoice'",
			{ firmId : { value : firm.getId(), cfsqltype : "cf_sql_bigint" } }
		).next_value );
	}

		/** A matter of the other firm (made once). */
	private struct function theirMatter(){
		if ( structKeyExists( variables, "theirs" ) ) {
			return variables.theirs;
		}

		var enquiry = intakeService.create( other.getId(), { parties : [ { givenNames : "Tara", familyName : "Theirs" } ] } );
		var checker = { id : otherOwner.getId(), name : "Other" };
		var check   = conflictService.run( other.getId(), enquiry.id, checker );

		conflictService.decide( other.getId(), check.id, { outcome : "no_conflict", reasons : "Checked." }, checker );

		var accepted = intakeService.accept( other.getId(), enquiry.id, 0 );
		var matter   = call( "/api/v1/matters", "POST", { enquiryId : accepted.id, title : "Their matter" }, otherOwnerToken, "#PREFIX#two.test" );

		expect( matter.status ).toBe( 201, serializeJSON( matter.body ) );
		variables.theirs = matter.body.data;

		return variables.theirs;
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
	 * Billing rows and matters go first, then the firms: deleting a firm that
	 * still holds them in one statement can pass MySQL's limit on how many
	 * tables one cascade may touch.
	 */
	private function cleanup(){
		var firmIds = "SELECT id FROM firms WHERE slug LIKE :p";

		for ( var table in [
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
