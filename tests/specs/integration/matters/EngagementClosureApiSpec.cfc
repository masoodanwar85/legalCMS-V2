/**
 * Engagement and closure (plan modules B03 and B12): scope that is fixed once
 * a client accepts it, instructions that are replaced and never changed, and a
 * matter that closes only when every open point the other modules report is
 * clear or explained.
 *
 * Fixtures are invented names and `example.test` addresses.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-closing-";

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

		variables.firm  = firms.createFirm( name = "Closing One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Closing Two", slug = PREFIX & "two" );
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
		describe( "Engagement and closure", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			describe( "engagements", function(){

				it( "is accepted only when every client has, and its text is then fixed", function(){
					var matter = openMatter( [ "Ada Joint", "Ben Joint" ], "Joint wills" );
					var draft  = draftFor( matter );

					expect( draft.status ).toBe( "draft" );
					expect( draft.outstanding.len() ).toBe( 2 );

					var edited = call( "/api/v1/engagements/#draft.id#", "PATCH", { scope : "Two wills", version : draft.version }, clerkToken );

					expect( edited.status ).toBe( 200, serializeJSON( edited.body ) );

					// Evidence must be of the text as it now stands.
					expect( acceptBy( draft, 1 ).status ).toBe( 409 );

					var first = acceptBy( edited.body.data, 1 );

					expect( first.status ).toBe( 200, serializeJSON( first.body ) );
					expect( first.body.data.status ).toBe( "partly_accepted" );
					expect( first.body.data.acceptances[ 1 ].clientName ).toBe( matter.clients[ 1 ].name );
					expect( acceptBy( edited.body.data, 1 ).status ).toBe( 422 );

					var late = call( "/api/v1/engagements/#draft.id#", "PATCH", { scope : "Everything" }, clerkToken );

					expect( late.status ).toBe( 422 );

					var both = acceptBy( first.body.data, 2 );

					expect( both.body.data.status ).toBe( "accepted" );
					expect( both.body.data.scope ).toBe( "Two wills" );
				} );

				it( "supersedes the one it replaces once accepted, and keeps both", function(){
					var matter = openMatter( "Rita Rescope", "Rescoped work" );
					var old    = acceptBy( draftFor( matter ), 1 ).body.data;
					var next   = draftFor( matter, { title : "Wider scope", replacesEngagementId : old.id } );

					expect( call( "/api/v1/engagements/#old.id#", "GET", {}, clerkToken ).body.data.status ).toBe( "accepted" );
					expect( acceptBy( next, 1 ).body.data.status ).toBe( "accepted" );

					var listed = call( "/api/v1/engagements?matterId=#matter.id#", "GET", {}, clerkToken ).body.data;

					expect( listed.map( ( e ) => e.status ) ).toBe( [ "accepted", "superseded" ] );
					expect( listed[ 2 ].scope ).toBe( old.scope );
					expect( call( "/api/v1/engagements/#old.id#/finish", "POST", { reason : "Done", version : listed[ 2 ].version }, clerkToken ).status ).toBe( 422 );

					var ended = call( "/api/v1/engagements/#next.id#/finish", "POST", { reason : "Work finished", version : next.version }, clerkToken );

					expect( ended.status ).toBe( 200, serializeJSON( ended.body ) );
					expect( ended.body.data.status ).toBe( "ended" );
					expect( ended.body.data.endedOn ).toBe( today );
				} );

				it( "refuses a future acceptance, an unknown way, a missing scope and matters of different clients", function(){
					var matter   = openMatter( "Finn Future", "Future" );
					var stranger = openMatter( "Someone Else", "Not theirs" );
					var draft    = draftFor( matter );
					var tomorrow = dateFormat( dateAdd( "d", 2, now() ), "yyyy-mm-dd" );
					var uri      = "/api/v1/engagements/#draft.id#/accept";
					var clientId = matter.clients[ 1 ].clientId;

					expect( call( uri, "POST", { clientId : clientId, acceptedOn : tomorrow, acceptanceMethod : "signed", version : draft.version }, clerkToken ).body.error.fieldErrors ).toHaveKey( "acceptedOn" );
					expect( call( uri, "POST", { clientId : clientId, acceptedOn : today, acceptanceMethod : "telepathy", version : draft.version }, clerkToken ).status ).toBe( 422 );
					expect( call( uri, "POST", { clientId : stranger.clients[ 1 ].clientId, acceptedOn : today, acceptanceMethod : "signed", version : draft.version }, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/engagements", "POST", { matterIds : [ matter.id ], title : "No scope", scope : " " }, clerkToken ).body.error.fieldErrors ).toHaveKey( "scope" );
					expect( call( "/api/v1/engagements", "POST", { matterIds : [ matter.id, stranger.id ], title : "Both", scope : "Both" }, clerkToken ).body.error.fieldErrors ).toHaveKey( "matterIds" );
					expect( call( "/api/v1/engagements/#draft.id#", "GET", {}, clerkToken ).body.data.status ).toBe( "draft" );
				} );

				it( "hides an engagement from anyone walled out of one of its matters", function(){
					var seen   = openMatter( "Wally Wall", "Seen" );
					var hidden = openMatter( "Wally Wall", "Hidden", seen );
					var shared = draftFor( seen, { matterIds : [ seen.id, hidden.id ] } );

					expect( shared.matters.len() ).toBe( 2 );
					deny( hidden.id );

					expect( call( "/api/v1/engagements/#shared.id#", "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/engagements?matterId=#seen.id#", "GET", {}, clerkToken ).body.data ).toBeEmpty();
					expect( call( "/api/v1/engagements/#shared.id#", "PATCH", { title : "Mine" }, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/engagements", "POST", { matterIds : [ hidden.id ], title : "X", scope : "X" }, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/engagements/#shared.id#", "GET", {}, ownerToken ).body.data.title ).toBe( shared.title );
					expect( serializeJSON( call( "/api/v1/matters/#seen.id#", "GET", {}, clerkToken ).body.data.timeline ) ).notToInclude( "drafted:" );
				} );

				it( "replaces an engagement only with one that covers all its matters, also when the last client to accept leaves", function(){
					var main   = openMatter( [ "Lena Leaver", "Stan Stayer" ], "Main" );
					var side   = openMatter( "Stan Stayer", "Side" );
					var spare  = side.clients[ 1 ];
					var stayer = main.clients.filter( ( c ) => c.name == "Stan Stayer" )[ 1 ];
					var leaver = main.clients.filter( ( c ) => c.name == "Lena Leaver" )[ 1 ];

					expect( call( "/api/v1/matter-clients", "POST", { matterId : side.id, clientId : stayer.clientId }, ownerToken ).status ).toBe( 201 );
					expect( call( "/api/v1/matter-clients/#spare.id#", "DELETE", {}, ownerToken ).status ).toBe( 204 );

					var old = draftFor( main, { matterIds : [ main.id, side.id ] } );

					expect(
						call( "/api/v1/engagements", "POST", { matterIds : [ main.id ], title : "Part", scope : "Part", replacesEngagementId : old.id }, ownerToken ).body.error.fieldErrors
					).toHaveKey( "matterIds" );

					var fresh = draftFor( main, { matterIds : [ main.id, side.id ], replacesEngagementId : old.id } );
					var place = fresh.outstanding.map( ( o ) => o.clientId ).find( stayer.clientId );

					expect( acceptBy( fresh, place ).body.data.status ).toBe( "partly_accepted" );
					expect( call( "/api/v1/matter-clients/#leaver.id#", "DELETE", {}, ownerToken ).status ).toBe( 204 );
					expect( call( "/api/v1/engagements/#fresh.id#", "GET", {}, ownerToken ).body.data.status ).toBe( "accepted" );
					expect( call( "/api/v1/engagements/#old.id#", "GET", {}, ownerToken ).body.data.status ).toBe( "superseded" );
				} );

			} );

			describe( "instructions", function(){

				it( "keeps the earlier instruction when the client changes their mind", function(){
					var matter = openMatter( "Ines Instruct", "Instructions" );
					var first  = instruct( matter, { instruction : "Sell the house" } );

					expect( first.status ).toBe( 201, serializeJSON( first.body ) );

					var second = instruct( matter, { instruction : "Keep the house", supersedesInstructionId : first.body.data.id } );

					expect( second.status ).toBe( 201, serializeJSON( second.body ) );

					var listed = call( "/api/v1/instructions?matterId=#matter.id#", "GET", {}, clerkToken ).body.data;

					expect( listed.map( ( i ) => i.instruction ) ).toBe( [ "Keep the house", "Sell the house" ] );
					expect( listed[ 2 ].supersededById ).toBe( second.body.data.id );
					expect( listed[ 1 ].supersededById ).toBe( "" );

					// One instruction is replaced once, and there is no way to edit one.
					expect( instruct( matter, { instruction : "Rent it", supersedesInstructionId : first.body.data.id } ).status ).toBe( 422 );
					expect( () => call( "/api/v1/instructions/#first.body.data.id#", "PATCH", { instruction : "Never said" }, ownerToken ) ).toThrow();
				} );

				it( "takes instructions only from the matter's clients, and not once it is closed", function(){
					var matter   = openMatter( "Nell Notclient", "Who instructs" );
					var stranger = openMatter( "Sid Stranger", "Other work" );

					expect( instruct( matter, { clientId : stranger.clients[ 1 ].clientId } ).body.error.fieldErrors ).toHaveKey( "clientId" );

					var theirs = instruct( stranger ).body.data;

					expect( instruct( matter, { supersedesInstructionId : theirs.id } ).status ).toBe( 422 );

					closeMatter( matter );

					expect( instruct( matter ).status ).toBe( 422 );
					expect( call( "/api/v1/instructions?matterId=#matter.id#", "GET", {}, clerkToken ).body.data ).toBeEmpty();
				} );

			} );

			describe( "closing", function(){

				it( "needs a reason for each open point, and someone allowed to close", function(){
					var matter = openMatter( "Cleo Close", "Ready to close" );
					var begun  = start( matter );

					expect( begun.status ).toBe( 201, serializeJSON( begun.body ) );
					expect( start( matter ).status ).toBe( 409 );

					var closing = begun.body.data;
					var results = resultsOf( closing );

					// One check from each module, so a module that stops registering is noticed.
					expect( results.keyArray().sort( "text" ) ).toBe( [ "custody", "deadlines", "estate", "invoices", "proceedings", "safe_custody", "sub_matters", "tasks", "trust_money", "unbilled_work", "wills" ] );
					expect( results.custody ).toBe( "confirm" );
					expect( results.filter( ( key, result ) => result != "clear" ).count() ).toBe( 1 );
					expect( closing.canClose ).toBeFalse();

					var early = act( closing, "close", {}, ownerToken );

					expect( early.status ).toBe( 422 );
					expect( statusOf( matter ) ).toBe( "open" );
					expect( act( closing, "explain", { checkKey : "tasks", note : "Nothing to say" } ).status ).toBe( 422 );

					var ready = act( closing, "explain", { checkKey : "custody", note : "None held" } ).body.data;

					expect( ready.canClose ).toBeTrue();
					expect( act( ready, "close", {}, clerkToken ).status ).toBe( 403 );
					expect( statusOf( matter ) ).toBe( "open" );

					var closed = act( ready, "close", {}, ownerToken );

					expect( closed.status ).toBe( 200, serializeJSON( closed.body ) );
					expect( closed.body.data.status ).toBe( "closed" );

					var shown = call( "/api/v1/matters/#matter.id#", "GET", {}, clerkToken ).body.data;

					expect( shown.status ).toBe( "closed" );
					expect( shown.closedOn ).toBe( today );
					expect( act( closed.body.data, "close", {}, ownerToken ).status ).toBe( 422 );
				} );

				it( "reports what each module still has open", function(){
					var matter = openMatter( "Olga Openends", "Loose ends" );
					var child  = openMatter( "Olga Openends", "Part of it" );
					var ledger = openLedger( matter.id, "Olga Openends" );

					expect( call( "/api/v1/matters/#child.id#", "PATCH", { parentMatterId : matter.id }, ownerToken ).status ).toBe( 200 );
					receive( ledger.id, "50.00", "2021-08-02" );
					addTask( matter );
					expect( call( "/api/v1/time-entries", "POST", { matterId : matter.id, durationMinutes : 6, description : "Work", workDate : "2020-04-01" }, clerkToken ).status ).toBe( 201 );
					addDeadline( matter, "File" );
					expect( call( "/api/v1/proceedings", "POST", { matterId : matter.id, title : "Openends v Example", courtName : "Example Court" }, clerkToken ).status ).toBe( 201 );

					var closing = start( matter ).body.data;
					var results = resultsOf( closing );

					for ( var key in [ "deadlines", "proceedings", "sub_matters", "tasks", "trust_money", "unbilled_work" ] ) {
						expect( results[ key ] ).toBe( "attention", key );
					}
					expect( results.invoices ).toBe( "clear" );

					// No balance is shown: people without the trust permission read this too.
					expect( serializeJSON( closing ) ).notToInclude( "50.00" );
					expect( closing.checks[ 1 ] ).notToHaveKey( "state" );
				} );

				it( "does not count a sub-matter or a shared proceeding behind a wall", function(){
					var matter = openMatter( "Hugo Hidden", "Parent" );
					var child  = openMatter( "Hugo Hidden", "Walled part" );

					expect( call( "/api/v1/matters/#child.id#", "PATCH", { parentMatterId : matter.id }, ownerToken ).status ).toBe( 200 );

					var proceeding = call( "/api/v1/proceedings", "POST", { matterId : matter.id, title : "Hidden v Example", courtName : "Example Court" }, ownerToken ).body.data;

					expect( call( "/api/v1/matter-proceedings", "POST", { proceedingId : proceeding.id, matterId : child.id }, ownerToken ).status ).toBe( 201 );
					deny( child.id );

					var results = resultsOf( start( matter ).body.data );

					expect( results.sub_matters ).toBe( "clear" );
					expect( results.proceedings ).toBe( "clear" );
				} );

				it( "checks again when closing, and drops a note about something that has changed", function(){
					var matter  = openMatter( "Chloe Change", "Moving target" );
					var ledger  = openLedger( matter.id, "Chloe Change" );
					receive( ledger.id, "50.00", "2021-08-02" );

					var closing = start( matter ).body.data;

					var noted = act( closing, "explain", { checkKey : "custody", note : "None held" } ).body.data;

					// A note moves the version: nobody closes on one they have not read.
					expect( act( closing, "explain", { checkKey : "trust_money", note : "Mine" } ).status ).toBe( 409 );

					var ready = act( noted, "explain", { checkKey : "trust_money", note : "Unclaimed, owner traced" } ).body.data;

					expect( ready.canClose ).toBeTrue();

					// Same words, other balance: the note was about $50.
					receive( ledger.id, "9000.00", "2021-08-03" );

					var refused = act( ready, "close", {}, ownerToken );

					expect( refused.status ).toBe( 422 );
					expect( statusOf( matter ) ).toBe( "open" );

					var fresh = call( "/api/v1/matter-closures?matterId=#matter.id#", "GET", {}, ownerToken ).body.data.current;

					expect( fresh.canClose ).toBeFalse();
					expect( fresh.checks.filter( ( c ) => c.checkKey == "trust_money" )[ 1 ].note ).toBe( "" );
					expect( fresh.checks.filter( ( c ) => c.checkKey == "custody" )[ 1 ].note ).toBe( "None held" );

					// Whoever still has the old findings open cannot act on them.
					expect( act( ready, "close", {}, ownerToken ).status ).toBe( 409 );
					expect( act( ready, "explain", { checkKey : "trust_money", note : "Fine" } ).status ).toBe( 409 );
					expect( call( "/api/v1/matter-closures/#fresh.id#/close", "POST", {}, ownerToken ).status ).toBe( 422 );
				} );

				it( "drops the note when a different deadline is open, though the count is the same", function(){
					var matter  = openMatter( "Della Swap", "Swapped deadlines" );
					var first   = addDeadline( matter, "First" );
					var closing = start( matter ).body.data;
					var noted   = act( closing, "explain", { checkKey : "deadlines", note : "Not needed" } ).body.data;

					addDeadline( matter, "Second" );
					queryExecute( "UPDATE deadlines SET status = 'met' WHERE id = :id", { id : first.id } );

					var again = act( noted, "recheck" ).body.data.checks.filter( ( c ) => c.checkKey == "deadlines" )[ 1 ];

					expect( again.detail ).toBe( noted.checks.filter( ( c ) => c.checkKey == "deadlines" )[ 1 ].detail );
					expect( again.note ).toBe( "" );
				} );

				it( "hides a finding about a sub-matter that is walled afterwards", function(){
					var matter = openMatter( "Wanda Later", "Parent" );
					var child  = openMatter( "Wanda Later", "Walled later" );

					expect( call( "/api/v1/matters/#child.id#", "PATCH", { parentMatterId : matter.id }, ownerToken ).status ).toBe( 200 );
					expect( resultsOf( start( matter ).body.data ).sub_matters ).toBe( "attention" );
					deny( child.id );

					var uri = "/api/v1/matter-closures?matterId=#matter.id#";

					expect( resultsOf( call( uri, "GET", {}, clerkToken ).body.data.current ).sub_matters ).toBe( "clear" );
					expect( resultsOf( call( uri, "GET", {}, ownerToken ).body.data.current ).sub_matters ).toBe( "attention" );
				} );

				it( "asks whether a fixed fee has been billed", function(){
					var matter = openMatter( "Fay Fixed", "Fixed fee" );

					expect( call( "/api/v1/charging-rules", "POST", { matterId : matter.id, effectiveFrom : "2020-01-01", basis : "fixed_fee", fixedFeeAmount : "900.00" }, ownerToken ).status ).toBe( 201 );
					expect( resultsOf( start( matter ).body.data ).unbilled_work ).toBe( "confirm" );
				} );

				it( "takes no work saved in the same instant as the closing", function(){
					var matter   = openMatter( "Ravi Race", "Closing now" );
					var template = call( "/api/v1/workflow-templates", "POST", { name : "Race #createUUID()#" }, ownerToken ).body.data;

					expect( call( "/api/v1/workflow-steps", "POST", { workflowVersionId : template.draftVersionId, title : "Step" }, ownerToken ).status ).toBe( 201 );
					expect( call( "/api/v1/workflow-versions/#template.draftVersionId#/publish", "POST", {}, ownerToken ).status ).toBe( 200 );

					var attempts = [
						{ path : "tasks", params : { title : "Late" } },
						{ path : "workflow-instances", params : { templateId : template.id } },
						{ path : "deadlines", params : { kind : "court", title : "Late", dueOn : "2030-01-15", sourceType : "legislation", sourceReference : "Example rule" } },
						{ path : "time-entries", params : { durationMinutes : 6, description : "Late", workDate : "2020-04-01" } },
						{ path : "timers", params : {} },
						{ path : "disbursements", params : { incurredOn : "2020-04-01", description : "Late", amountExGst : "10.00", paidFrom : "firm" } },
						{ path : "instructions", params : { clientId : matter.clients[ 1 ].clientId, givenOn : today, givenHow : "phone", instruction : "Late" } }
					];

					for ( var attempt in attempts ) {
						queryExecute( "UPDATE matters SET status = 'open', closed_on = NULL WHERE id = :id", { id : matter.id } );

						var name = "closing" & replace( createUUID(), "-", "", "all" );

						// Someone else is part way through closing it: locked and closed, not yet committed.
						thread action="run" name=name matterId=matter.id {
							transaction {
								queryExecute( "UPDATE matters SET status = 'closed', closed_on = '2026-01-01' WHERE id = :id", { id : attributes.matterId } );
								sleep( 1200 );
							}
						}
						sleep( 400 );

						var params = { matterId : matter.id };

						params.append( attempt.params );

						var late = call( "/api/v1/#attempt.path#", "POST", params, clerkToken );

						thread action="join" name=name;
						expect( cfthread[ name ].status ).toBe( "COMPLETED" );
						expect( late.status ).toBe( 422, attempt.path & serializeJSON( late.body ) );
						expect( late.body.error.fieldErrors ).toHaveKey( "matterId", attempt.path );
					}
				} );

				it( "stops finished work being reopened, and proceedings being added, once closed", function(){
					var matter     = openMatter( "Petra Past", "Finished work" );
					var elsewhere  = openMatter( "Olive Other", "Another matter" );
					var task       = call( "/api/v1/tasks", "POST", { matterId : matter.id, title : "Done" }, ownerToken ).body.data;
					var deadline   = addDeadline( matter, "Met" );
					var proceeding = call( "/api/v1/proceedings", "POST", { matterId : elsewhere.id, title : "Other v Example", courtName : "Example Court" }, ownerToken ).body.data;

					task     = call( "/api/v1/tasks/#task.id#/complete", "POST", { version : task.version }, ownerToken ).body.data;
					deadline = call( "/api/v1/deadlines/#deadline.id#/complete", "POST", { version : deadline.version }, ownerToken ).body.data;
					expect( task.status ).toBe( "done" );
					expect( deadline.status ).toBe( "met" );
					closeMatter( matter );

					var attempts = [
						{ path : "tasks/#task.id#/reopen", params : { version : task.version } },
						{ path : "deadlines/#deadline.id#/reopen", params : { version : deadline.version, reason : "Again" } },
						{ path : "proceedings", params : { matterId : matter.id, title : "Late v Example", courtName : "Example Court" } },
						{ path : "matter-proceedings", params : { matterId : matter.id, proceedingId : proceeding.id } }
					];

					for ( var attempt in attempts ) {
						var late = call( "/api/v1/#attempt.path#", "POST", attempt.params, ownerToken );

						expect( late.status ).toBe( 422, attempt.path & serializeJSON( late.body ) );
						expect( late.body.error.fieldErrors ).toHaveKey( "matterId", attempt.path );
					}

					expect( call( "/api/v1/matters/#matter.id#/reopen", "POST", { reason : "More to do" }, ownerToken ).status ).toBe( 200 );

					for ( var attempt in attempts ) {
						expect( call( "/api/v1/#attempt.path#", "POST", attempt.params, ownerToken ).status ).toBeLT( 300, attempt.path );
					}
				} );

				it( "can be called off, and started again", function(){
					var matter  = openMatter( "Cal Calloff", "Not yet" );
					var closing = start( matter ).body.data;

					expect( act( closing, "cancel", { reason : "" } ).status ).toBe( 422 );

					var off = act( closing, "cancel", { reason : "Client has more work" } );

					expect( off.status ).toBe( 200, serializeJSON( off.body ) );
					expect( off.body.data.status ).toBe( "cancelled" );
					expect( act( off.body.data, "close", {}, ownerToken ).status ).toBe( 422 );
					expect( statusOf( matter ) ).toBe( "open" );
					expect( start( matter ).status ).toBe( 201 );
				} );

				it( "keeps every closing and reopening", function(){
					var matter = openMatter( "Rory Reopen", "Round trip" );

					closeMatter( matter );

					var uri = "/api/v1/matters/#matter.id#/reopen";

					expect( call( "/api/v1/matters/#matter.id#", "PATCH", { status : "open" }, ownerToken ).status ).toBe( 422 );
					expect( call( uri, "POST", { reason : "More to do" }, clerkToken ).status ).toBe( 403 );
					expect( call( uri, "POST", {}, ownerToken ).status ).toBe( 422 );

					var reopened = call( uri, "POST", { reason : "Another asset found" }, ownerToken );

					expect( reopened.status ).toBe( 200, serializeJSON( reopened.body ) );
					expect( reopened.body.data.status ).toBe( "open" );
					expect( reopened.body.data.closedOn ).toBe( "" );
					expect( call( uri, "POST", { reason : "Again" }, ownerToken ).status ).toBe( 422 );

					closeMatter( matter );

					var cycles = call( "/api/v1/matter-closures?matterId=#matter.id#", "GET", {}, clerkToken ).body.data.cycles;

					expect( cycles.map( ( c ) => c.cycleNumber ) ).toBe( [ 2, 1 ] );
					expect( cycles[ 1 ].reopenedOn ).toBe( "" );
					expect( cycles[ 2 ].reopenedReason ).toBe( "Another asset found" );
					expect( cycles[ 2 ].request.checks.filter( ( c ) => c.checkKey == "custody" )[ 1 ].note ).toBe( "None held" );
				} );

				it( "closes with an invoice unpaid, and paying it does not reopen the matter", function(){
					var invoice = issuedInvoice( "Una Unpaid", 60 );
					var matter  = call( "/api/v1/matters/#invoice.matterId#", "GET", {}, ownerToken ).body.data;
					var closing = start( matter ).body.data;

					expect( resultsOf( closing ).invoices ).toBe( "attention" );

					closeMatter( matter, closing );

					var paid = call(
						"/api/v1/payments",
						"POST",
						{ receivedOn : "2020-06-10", amount : invoice.total, paymentMethod : "eft", allocations : [ { invoiceId : invoice.id, amount : invoice.total } ] },
						ownerToken,
						"#PREFIX#one.test",
						createUUID()
					);

					expect( paid.status ).toBe( 201, serializeJSON( paid.body ) );
					expect( statusOf( matter ) ).toBe( "closed" );
				} );

			} );

			describe( "who may see and do it", function(){

				it( "keeps one firm's records away from another, and from a walled-out user", function(){
					var matter     = openMatter( "Iris Isolated", "Isolation" );
					var engagement = draftFor( matter );
					var closing    = start( matter ).body.data;
					var host       = "#PREFIX#two.test";

					instruct( matter );
					deny( matter.id );

					for ( var caller in [ { token : otherOwnerToken, host : host }, { token : clerkToken, host : "#PREFIX#one.test" } ] ) {
						for ( var path in [ "engagements", "instructions", "matter-closures" ] ) {
							expect( call( "/api/v1/#path#?matterId=#matter.id#", "GET", {}, caller.token, caller.host ).status ).toBe( 404, path );
						}

						expect( call( "/api/v1/engagements/#engagement.id#", "GET", {}, caller.token, caller.host ).status ).toBe( 404 );
						expect( call( "/api/v1/engagements/#engagement.id#", "PATCH", { title : "Taken" }, caller.token, caller.host ).status ).toBe( 404 );
						expect( call( "/api/v1/engagements/#engagement.id#/accept", "POST", { clientId : matter.clients[ 1 ].clientId, acceptedOn : today, acceptanceMethod : "signed", version : 1 }, caller.token, caller.host ).status ).toBe( 404 );
						expect( call( "/api/v1/engagements/#engagement.id#/finish", "POST", { reason : "x", version : 1 }, caller.token, caller.host ).status ).toBe( 404 );
						expect( call( "/api/v1/engagements", "POST", { matterIds : [ matter.id ], title : "x", scope : "x" }, caller.token, caller.host ).status ).toBe( 422 );
						expect( call( "/api/v1/instructions", "POST", { matterId : matter.id, clientId : matter.clients[ 1 ].clientId, givenOn : today, givenHow : "phone", instruction : "x" }, caller.token, caller.host ).status ).toBe( 404 );
						expect( call( "/api/v1/matter-closures", "POST", { matterId : matter.id, outcome : "x" }, caller.token, caller.host ).status ).toBe( 404 );

						for ( var step in [ "recheck", "explain", "cancel" ] ) {
							expect( call( "/api/v1/matter-closures/#closing.id#/#step#", "POST", { checkKey : "custody", note : "x", reason : "x", version : closing.version }, caller.token, caller.host ).status ).toBe( 404, step );
						}
					}

					expect( call( "/api/v1/matter-closures/#closing.id#/close", "POST", { version : closing.version }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/matters/#matter.id#/reopen", "POST", { reason : "x" }, otherOwnerToken, host ).status ).toBe( 404 );

					var mine = call( "/api/v1/matter-closures?matterId=#matter.id#", "GET", {}, ownerToken ).body.data.current;

					expect( mine.status ).toBe( "open" );
					expect( mine.version ).toBe( closing.version );
					expect( call( "/api/v1/engagements/#engagement.id#", "GET", {}, ownerToken ).body.data.title ).toBe( engagement.title );
					expect( call( "/api/v1/instructions?matterId=#matter.id#", "GET", {}, ownerToken ).body.data.len() ).toBe( 1 );
				} );

				it( "needs the matter permissions", function(){
					var matter = openMatter( "Perry Permission", "Permissions" );

					for ( var path in [ "engagements", "instructions", "matter-closures" ] ) {
						expect( call( "/api/v1/#path#?matterId=#matter.id#", "GET", {}, nobodyToken ).status ).toBe( 403, path );
						expect( call( "/api/v1/#path#", "POST", { matterId : matter.id }, nobodyToken ).status ).toBe( 403, path );
					}
				} );

			} );

		} );
	}

	/* ----------------------------------------------------------- helpers */

	private struct function draftFor( required struct matter, struct more = {} ){
		var input = { matterIds : [ arguments.matter.id ], title : "Engagement", scope : "The work agreed" };

		input.append( arguments.more );

		var res = call( "/api/v1/engagements", "POST", input, ownerToken );

		expect( res.status ).toBe( 201, serializeJSON( res.body ) );

		return res.body.data;
	}

	/** The nth client still to accept does so, on the engagement as the caller read it. */
	private struct function acceptBy( required struct engagement, required numeric place ){
		var clientIds = arguments.engagement.acceptances.map( ( a ) => a.clientId );

		clientIds.append( arguments.engagement.outstanding.map( ( o ) => o.clientId ), true );

		return call(
			"/api/v1/engagements/#arguments.engagement.id#/accept",
			"POST",
			{ clientId : clientIds[ arguments.place ], acceptedOn : today, acceptanceMethod : "signed", evidenceNote : "Signed letter", version : arguments.engagement.version },
			clerkToken
		);
	}

	private struct function instruct( required struct matter, struct more = {} ){
		var input = {
			matterId    : arguments.matter.id,
			clientId    : arguments.matter.clients[ 1 ].clientId,
			givenOn     : today,
			givenHow    : "phone",
			instruction : "Go ahead"
		};

		input.append( arguments.more );

		return call( "/api/v1/instructions", "POST", input, ownerToken );
	}

	private struct function start( required struct matter ){
		return call( "/api/v1/matter-closures", "POST", { matterId : arguments.matter.id, outcome : "Work finished" }, ownerToken );
	}

	private struct function act( required struct closing, required string step, struct more = {}, string token = clerkToken ){
		var input = { version : arguments.closing.version };

		input.append( arguments.more );

		return call( "/api/v1/matter-closures/#arguments.closing.id#/#arguments.step#", "POST", input, arguments.token );
	}

	/** Close it the whole way, explaining whatever is open. */
	private function closeMatter( required struct matter, struct closing = {} ){
		var current = arguments.closing.isEmpty() ? start( arguments.matter ).body.data : arguments.closing;

		for ( var check in current.checks ) {
			if ( check.result != "clear" ) {
				current = act( current, "explain", { checkKey : check.checkKey, note : "None held" } ).body.data;
			}
		}

		var closed = act( current, "close", {}, ownerToken );

		expect( closed.status ).toBe( 200, serializeJSON( closed.body ) );
	}

	private struct function resultsOf( required struct closing ){
		var found = {};

		for ( var check in arguments.closing.checks ) {
			found[ check.checkKey ] = check.result;
		}

		return found;
	}

	private string function statusOf( required struct matter ){
		return call( "/api/v1/matters/#arguments.matter.id#", "GET", {}, ownerToken ).body.data.status;
	}

	private struct function addDeadline( required struct matter, required string title ){
		var res = call(
			"/api/v1/deadlines",
			"POST",
			{ matterId : arguments.matter.id, kind : "court", title : arguments.title, dueOn : "2030-01-15", sourceType : "legislation", sourceReference : "Example rule" },
			clerkToken
		);

		expect( res.status ).toBe( 201, serializeJSON( res.body ) );

		return res.body.data;
	}

	private function addTask( required struct matter ){
		expect( call( "/api/v1/tasks", "POST", { matterId : arguments.matter.id, title : "Still to do" }, ownerToken ).status ).toBe( 201 );
	}

	private function deny( required numeric matterId ){
		expect( call( "/api/v1/matter-access", "POST", { matterId : arguments.matterId, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBe( 201 );
	}

	/** A matter for these clients (one name or a list), or for the same clients as `sameAs`. */
	private struct function openMatter( required any clientNames, required string title, struct sameAs = {} ){
		var names   = isArray( arguments.clientNames ) ? arguments.clientNames : [ arguments.clientNames ];
		var parties = [];

		for ( var name in names ) {
			parties.append( { givenNames : listFirst( name, " " ), familyName : listRest( name, " " ) } );
		}

		var enquiry = intakeService.create( firm.getId(), { parties : parties } );
		var check   = conflictService.run( firm.getId(), enquiry.id, ownerUser );

		conflictService.decide( firm.getId(), check.id, { outcome : "no_conflict", reasons : "Checked." }, ownerUser );
		intakeService.accept( firm.getId(), enquiry.id, 0 );

		var res = call( "/api/v1/matters", "POST", { enquiryId : enquiry.id, title : arguments.title }, ownerToken );

		expect( res.status ).toBe( 201, serializeJSON( res.body ) );

		if ( arguments.sameAs.isEmpty() ) {
			return res.body.data;
		}

		// Each enquiry makes its own client, so swap in the other matter's.
		expect( call( "/api/v1/matter-clients", "POST", { matterId : res.body.data.id, clientId : arguments.sameAs.clients[ 1 ].clientId }, ownerToken ).status ).toBe( 201 );
		expect( call( "/api/v1/matter-clients/#res.body.data.clients[ 1 ].id#", "DELETE", {}, ownerToken ).status ).toBe( 204 );

		return call( "/api/v1/matters/#res.body.data.id#", "GET", {}, ownerToken ).body.data;
	}

	/** A new open trust account with its own made-up number. */
	private struct function newAccount(){
		variables.accountSeq++;

		var res = call(
			"/api/v1/trust-accounts",
			"POST",
			{
				accountName     : "Closing One Law Practice Trust Account " & variables.accountSeq,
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
			"proceedings",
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
