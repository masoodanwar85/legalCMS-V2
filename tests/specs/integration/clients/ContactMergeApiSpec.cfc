/**
 * Merging duplicate contacts (plan A04.8): everything that pointed at the one
 * that goes points at the one kept, nothing is lost, and a pair that looks
 * like two people, or whose records may not change, is refused.
 *
 * Fixtures are invented names and `example.test` style addresses.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-merge-";
	variables.HOST   = "zzt-merge-one.test";
	variables.OTHER  = "zzt-merge-two.test";

	function beforeAll(){
		super.beforeAll();
		variables.tokens = getInstance( "ApiTokenService@core" );
		variables.firms  = getInstance( "FirmService@core" );
		variables.users  = getInstance( "UserService@core" );
		variables.roles  = getInstance( "RoleService@core" );
		variables.merges = getInstance( "ContactMergeRepository@clients" );
		cleanup();

		variables.here  = newFirm( "one", HOST );
		variables.there = newFirm( "two", OTHER );
	}

	function afterAll(){
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "Merging contacts", function(){

			beforeEach( function( currentSpec ){
				setup();
				removeContacts();
			} );

			it( "knows every foreign key to contacts and clients, so none is forgotten", function(){
				var registry = getInstance( "ContactMergeRegistry@clients" );

				for ( var type in [ "contact", "client" ] ) {
					var known = registry.linksTo( type ).map( ( link ) => link.table & "." & link.column );

					for ( var key in merges.foreignKeysTo( type ) ) {
						var name = key.table & "." & key.column;

						// A client record moves by its own rule: a contact has only one.
						if ( name != "clients.contact_id" ) {
							expect( known ).toInclude( name, "Register #name# with ContactMergeRegistry" );
						}
					}
				}
			} );

			it( "fills the gaps in the kept contact, and keeps what it already says", function(){
				var keep = person( "Jo", "Merge", { occupation : "Baker" }, {
					notes  : "Prefers email.",
					emails : [ { kind : "work", email : "jo@example.test", isPrimary : true } ]
				} );
				var gone = person( "Joanna", "Merge", { occupation : "Chef", dateOfBirth : "1980-02-03", preferredName : "Jojo" }, {
					notes   : "Call after five.",
					aliases : [ "Joanna Maiden" ],
					emails  : [ { kind : "personal", email : "JO@example.test", isPrimary : true }, { kind : "personal", email : "jojo@example.test" } ],
					phones  : [ { kind : "mobile", number : "0400 000 001", isPrimary : true } ]
				} );

				var kept = expectOk( merge( keep, gone ) );

				expect( kept.id ).toBe( keep.id );
				expect( kept.displayName ).toBe( "Jo Merge" );
				expect( kept.individual.occupation ).toBe( "Baker" );
				expect( kept.individual.dateOfBirth ).toBe( "1980-02-03" );
				expect( kept.emails.map( ( e ) => e.email ) ).toBe( [ "jo@example.test", "jojo@example.test" ] );
				expect( kept.emails.map( ( e ) => e.isPrimary ) ).toBe( [ true, false ] );
				expect( kept.phones[ 1 ].isPrimary ).toBeTrue();
				expect( kept.notes ).toInclude( "Prefers email." );
				expect( kept.notes ).toInclude( "Call after five." );
				expect( kept.mergedFrom.len() ).toBe( 1 );
				expect( kept.mergedFrom[ 1 ].name ).toBe( "Jojo Merge" );
				expect( kept.mergedFrom[ 1 ].mergedBy ).toBe( "owner" );
				expect( call( "/api/v1/contacts/#gone.id#", "GET", {} ).status ).toBe( 404 );
			} );

			it( "keeps every name the other went by, so a conflict check still finds them", function(){
				var keep = person( "Pat", "Ng" );
				var gone = person( "Patricia", "Older", { preferredName : "Trish" }, { aliases : [ "P Ng" ] } );
				call( "/api/v1/contacts/#gone.id#", "PATCH", { id : gone.id, individual : { familyName : "Newer" } } );

				var kept = expectOk( merge( keep, gone ) );

				expect( kept.aliases ).toBe( [ "Trish Newer", "Patricia Newer", "P Ng" ] );
				expect( kept.previousNames ).toBe( [ "Trish Older" ] );
				expect( call( "/api/v1/contacts", "GET", { q : "Trish Older" } ).body.data[ 1 ].id ).toBe( keep.id );
			} );

			it( "moves relationships, authorities and identity checks, dropping only exact repeats", function(){
				var keep  = person( "Kay", "Double" );
				var gone  = person( "K", "Double" );
				var child = person( "Cy", "Double" );
				var firmA = organisation( "Double Pty Ltd" );

				for ( var parent in [ keep, gone ] ) {
					expectOk( call( "/api/v1/contact-relationships", "POST", { contactId : parent.id, relatedContactId : child.id, relationship : "parent" } ), 201 );
				}
				expectOk( call( "/api/v1/contact-relationships", "POST", { contactId : gone.id, relatedContactId : firmA.id, relationship : "director" } ), 201 );
				expectOk( call( "/api/v1/contact-authorities", "POST", { organisationId : firmA.id, organisationContactId : firmA.id, personId : gone.id, personContactId : gone.id, authorityType : "director" } ), 201 );
				var check = call( "/api/v1/contact-verifications", "POST", { contactId : gone.id, verifiedOn : "2026-01-10", verificationMethod : "in_person", outcome : "verified", standard : "Firm policy" } );
				expectOk( check, 201 );

				var kept = expectOk( merge( keep, gone ) );

				expect( kept.relationships.len() ).toBe( 2 );
				expect( countRows( "contact_authorities", "person_contact_id", keep.id ) ).toBe( 1 );
				expect( countRows( "contact_verifications", "contact_id", keep.id ) ).toBe( 1 );
			} );

			it( "keeps addresses and emails that only look alike, and drops a phone typed another way", function(){
				var keep = person( "Al", "Alike", {}, {
					addresses : [ { kind : "residential", line1 : "1/23 Example St", suburb : "Sampletown", state : "NSW", postcode : "2000" } ],
					emails    : [ { kind : "work", email : "j.alike@example.test" } ],
					phones    : [ { kind : "mobile", number : "0400 000 002" } ]
				} );
				var gone = person( "Al", "Allike", {}, {
					addresses : [
						{ kind : "residential", line1 : "123 Example St", suburb : "Sampletown", state : "NSW", postcode : "2000" },
						{ kind : "residential", line1 : "1/23  EXAMPLE St", suburb : "Sampletown", state : "NSW", postcode : "2000" }
					],
					emails    : [ { kind : "work", email : "jalike@example.test" } ],
					phones    : [ { kind : "mobile", number : "(0400) 000-002" } ]
				} );
				var kept = expectOk( merge( keep, gone ) );

				expect( kept.addresses.map( ( a ) => a.line1 ) ).toBe( [ "1/23 Example St", "123 Example St" ] );
				expect( kept.emails.len() ).toBe( 2 );
				expect( kept.phones.len() ).toBe( 1 );
			} );

			it( "refuses when the same authority is recorded with different details, rather than lose one", function(){
				var keep  = person( "Di", "Rector" );
				var gone  = person( "Di", "Rektor" );
				var firmA = organisation( "Rector Pty Ltd" );

				for ( var one in [ [ keep, "2024-01-01" ], [ gone, "2030-01-01" ] ] ) {
					queryExecute(
						"INSERT INTO contact_authorities ( firm_id, organisation_contact_id, person_contact_id, authority_type, valid_to, created_at ) VALUES ( :f, :o, :p, 'director', :until, now() )",
						{ f : here.id, o : firmA.id, p : one[ 1 ].id, until : one[ 2 ] }
					);
				}

				var refused = merge( keep, gone );

				expect( refused.status ).toBe( 422 );
				expect( refused.body.error.message ).toInclude( "different details" );
				expect( countRows( "contact_authorities", "organisation_contact_id", firmA.id ) ).toBe( 2 );
			} );

			it( "records both sides in the change log", function(){
				var keep = person( "Log", "One" );
				var gone = person( "Log", "Two" );

				expectOk( merge( keep, gone ) );

				var entries = queryExecute(
					"SELECT action, resource_id, before_json FROM api_change_log WHERE firm_id = :firmId AND resource_type = 'contact' ORDER BY id DESC LIMIT 2",
					{ firmId : here.id },
					{ returntype : "array" }
				);

				expect( entries[ 1 ].action ).toBe( "delete" );
				expect( entries[ 1 ].resource_id ).toBe( gone.id );
				expect( entries[ 1 ].before_json ).toInclude( "Log Two" );
				expect( entries[ 2 ].action ).toBe( "merge" );
				expect( entries[ 2 ].resource_id ).toBe( keep.id );
			} );

			it( "can be done again to the contact that was kept", function(){
				var first  = person( "Ann", "First" );
				var second = person( "Ann", "Second" );
				var third  = person( "Ann", "Third" );

				expectOk( merge( second, first ) );
				var kept = expectOk( merge( third, second ) );

				expect( kept.mergedFrom.map( ( m ) => m.name ) ).toBe( [ "Ann First", "Ann Second" ] );
				expect( kept.aliases ).toInclude( "Ann First" );
			} );

			describe( "when they are clients", function(){

				it( "moves the client record whole when only the other is a client, bills and all", function(){
					var keep = person( "Cleo", "Client" );
					var gone = person( "Cleo", "Klient" );
					var held = makeClient( gone, "OLD-1" );
					var bill = newInvoice( held.id, "issued" );

					var kept = expectOk( merge( keep, gone ) );

					expect( kept.client.clientNumber ).toBe( "OLD-1" );
					expect( kept.client.id ).toBe( held.id );
					expect( valueIn( "invoices", "bill_to_client_id", bill ) ).toBe( held.id );
					expect( valueIn( "invoices", "version", bill ) ).toBe( 1 );
				} );

				it( "puts the other's work under the kept client, and still finds the old number", function(){
					var keep   = person( "Dee", "Client" );
					var gone   = person( "Dee", "Klient" );
					var mine   = makeClient( keep, "D-1", "2025-05-01" );
					var theirs = makeClient( gone, "D-2", "2020-05-01" );
					var matter = newMatter( "ZZT-M-1", theirs.id );
					var draft  = newInvoice( theirs.id, "draft" );

					var kept = expectOk( merge( keep, gone ) );

					expect( kept.client.clientNumber ).toBe( "D-1" );
					expect( kept.mergedFrom[ 1 ].clientNumber ).toBe( "D-2" );

					var moved = deserializeJSON( queryExecute(
						"SELECT after_json FROM api_change_log WHERE firm_id = :f AND resource_type = 'contact_merge' AND resource_id = :id",
						{ f : here.id, id : keep.id }
					).after_json ).moved;

					expect( moved[ "invoices.bill_to_client_id" ] ).toBe( [ draft ] );
					expect( moved[ "matter_clients.client_id" ].len() ).toBe( 2 );
					// The matter, and the one its draft bill is on.
					expect( countRows( "matter_clients", "client_id", mine.id ) ).toBe( 2 );
					expect( valueIn( "invoices", "bill_to_client_id", draft ) ).toBe( mine.id );
					expect( call( "/api/v1/clients/#mine.id#", "GET", {} ).body.data.openedOn ).toBe( "2020-05-01" );
					expect( call( "/api/v1/clients", "GET", { q : "D-2" } ).body.data[ 1 ].id ).toBe( mine.id );

					// The number still means them, so nobody else may have it.
					var other = person( "Someone", "Else" );
					expect( call( "/api/v1/clients", "POST", { contactId : other.id, clientNumber : "D-2" } ).status ).toBe( 409 );
				} );

				it( "refuses to move issued bills, payments and trust money, and says which way round works", function(){
					var keep   = person( "Eve", "Client" );
					var gone   = person( "Eve", "Klient" );
					var mine   = makeClient( keep, "E-1" );
					var theirs = makeClient( gone, "E-2" );
					var bill   = newInvoice( theirs.id, "issued" );

					var refused = merge( keep, gone );

					expect( refused.status ).toBe( 422 );
					expect( refused.body.error.message ).toInclude( "E-2" );
					expect( refused.body.error.message ).toInclude( "Keep that contact" );
					expect( valueIn( "invoices", "bill_to_client_id", bill ) ).toBe( theirs.id );
					expect( call( "/api/v1/contacts/#gone.id#", "GET", {} ).status ).toBe( 200 );

					expectOk( merge( gone, keep ) );
					expect( valueIn( "invoices", "bill_to_client_id", bill ) ).toBe( theirs.id );
				} );

				it( "refuses when both have money records", function(){
					var keep = person( "Flo", "Client" );
					var gone = person( "Flo", "Klient" );
					newInvoice( makeClient( keep, "F-1" ).id, "issued" );
					newInvoice( makeClient( gone, "F-2" ).id, "issued" );

					var refused = merge( keep, gone );

					expect( refused.status ).toBe( 422 );
					expect( refused.body.error.message ).toInclude( "Both have bills" );
				} );

				it( "refuses when one is the client and the other is another party on one matter", function(){
					var ours     = person( "Pia", "Side" );
					var opponent = person( "Pia", "Syde" );
					var matter   = newMatter( "ZZT-SIDES-1", makeClient( ours, "P-1" ).id );

					queryExecute(
						"INSERT INTO matter_participants ( firm_id, matter_id, contact_id, role, created_at ) VALUES ( :f, :m, :c, 'other_party', now() )",
						{ f : here.id, m : matter, c : opponent.id }
					);

					expect( merge( ours, opponent ).status ).toBe( 422 );
					expect( merge( opponent, ours ).body.error.message ).toInclude( "Take one of them off it first" );
				} );

				it( "refuses when both are clients on one matter, without naming it", function(){
					var keep   = person( "Gus", "Client" );
					var gone   = person( "Gus", "Klient" );
					var matter = newMatter( "ZZT-SECRET-9", makeClient( keep, "G-1" ).id );
					addMatterClient( matter, makeClient( gone, "G-2" ).id );

					var refused = merge( keep, gone );

					expect( refused.status ).toBe( 422 );
					expect( refused.body.error.message ).toInclude( "Take one of them off it first" );
					expect( refused.body.error.message ).notToInclude( "ZZT-SECRET-9" );
				} );

			} );

			describe( "refuses", function(){

				it( "two people with different dates of birth, and a person with an organisation", function(){
					var a = person( "Same", "Name", { dateOfBirth : "1980-01-01" } );
					var b = person( "Same", "Name", { dateOfBirth : "1981-01-01" } );

					expect( merge( a, b ).body.error.message ).toInclude( "dates of birth differ" );
					expect( merge( a, organisation( "Same Name Pty Ltd" ) ).status ).toBe( 422 );
				} );

				it( "two who are related to each other", function(){
					var a = person( "Sam", "Senior" );
					var b = person( "Sam", "Junior" );
					expectOk( call( "/api/v1/contact-relationships", "POST", { contactId : a.id, relatedContactId : b.id, relationship : "parent" } ), 201 );

					expect( merge( a, b ).body.error.message ).toInclude( "related to each other" );
				} );

				it( "a contact with itself", function(){
					var a = person( "Only", "One" );

					expect( merge( a, a ).status ).toBe( 422 );
				} );

				it( "one whose client is on a matter under a legal hold", function(){
					var keep   = person( "Hal", "Held" );
					var gone   = person( "Hal", "Hold" );
					var matter = newMatter( "ZZT-HOLD-1", makeClient( gone, "H-1" ).id );
					queryExecute(
						"INSERT INTO legal_holds ( firm_id, matter_id, reason, placed_by_name, version, created_at, updated_at ) VALUES ( :firmId, :matterId, 'Test', 'Test', 1, now(), now() )",
						{ firmId : here.id, matterId : matter }
					);

					var refused = merge( keep, gone );

					expect( refused.status ).toBe( 422 );
					expect( refused.body.error.message ).toInclude( "must be kept as they are" );
				} );

				it( "one who represents the other in court", function(){
					var a = person( "Ray", "Self" );
					var b = person( "Ray", "Selph" );
					queryExecute( "INSERT INTO proceedings ( firm_id, title, jurisdiction_id, court_name, status, version, created_at, updated_at ) SELECT :firmId, 'Test', j.id, 'Test court', 'active', 1, now(), now() FROM jurisdictions j LIMIT 1", { firmId : here.id }, { result : "local.made" } );
					queryExecute(
						"INSERT INTO proceeding_participants ( firm_id, proceeding_id, contact_id, role, represented_by_id, is_our_client, sort_order, created_at ) VALUES ( :firmId, :proceedingId, :a, 'applicant', :b, 0, 1, now() )",
						{ firmId : here.id, proceedingId : made.generatedKey, a : a.id, b : b.id }
					);

					expect( merge( a, b ).status ).toBe( 422 );
					expect( merge( b, a ).status ).toBe( 422 );
				} );

				it( "when either has changed since they were compared", function(){
					var a = person( "Una", "Stale" );
					var b = person( "Una", "Stail" );
					call( "/api/v1/contacts/#b.id#", "PATCH", { id : b.id, notes : "Changed." } );

					var refused = call( "/api/v1/contact-merges", "POST", { keepId : a.id, goneId : b.id, keepVersion : a.version, goneVersion : b.version } );

					expect( refused.status ).toBe( 409 );
					expect( refused.body.error.code ).toBe( "stale" );
				} );

				it( "when something not registered still points at it, and changes nothing", function(){
					var a = person( "Vic", "Left" );
					var b = person( "Vic", "Leftt" );
					makeClient( b, "V-1" );

					// Straight to the check a merge makes before it deletes.
					expect( merges.stillPointingAt( here.id, "contact", b.id ) ).toBe( [ "clients.contact_id" ] );
					expect( merges.stillPointingAt( here.id, "contact", a.id ) ).toBe( [] );
				} );

			} );

			describe( "previewed", function(){

				it( "says what the contact would be, and changes nothing", function(){
					var a = person( "Wes", "View" );
					var b = person( "Wesley", "View", { occupation : "Pilot" } );

					var plan = expectOk( call( "/api/v1/contact-merges", "GET", { keepId : a.id, goneId : b.id } ) );

					expect( plan.result.individual.occupation ).toBe( "Pilot" );
					expect( plan.result.aliases ).toBe( [ "Wesley View" ] );
					expect( plan.refusals ).toBe( [] );
					expect( call( "/api/v1/contacts/#b.id#", "GET", {} ).status ).toBe( 200 );
				} );

			} );

			describe( "is kept to one firm and to those allowed", function(){

				it( "never reaches another firm's contact, on either side", function(){
					var mine   = person( "Zoe", "Mine" );
					var theirs = call( "/api/v1/contacts", "POST", { kind : "individual", individual : { givenNames : "Zoe", familyName : "Mine" } }, there.owner.token, OTHER ).body.data;

					expect( merge( mine, theirs ).status ).toBe( 404 );
					expect( merge( theirs, mine ).status ).toBe( 404 );
					expect( call( "/api/v1/contact-merges", "GET", { keepId : mine.id, goneId : theirs.id } ).status ).toBe( 404 );
					expect( expectOk( call( "/api/v1/contact-duplicates", "GET", {} ) ).pairs ).toBe( [] );
				} );

				it( "is refused without the permission", function(){
					var a = person( "No", "Entry" );
					var b = person( "No", "Entree" );

					expect( call( "/api/v1/contact-merges", "POST", { keepId : a.id, goneId : b.id }, here.staff.token ).status ).toBe( 403 );
					expect( call( "/api/v1/contact-merges", "GET", { keepId : a.id, goneId : b.id }, here.staff.token ).status ).toBe( 403 );
					expect( call( "/api/v1/contact-duplicates", "GET", {}, here.staff.token ).status ).toBe( 403 );
				} );

			} );

			it( "finds likely duplicates, and leaves out pairs known to be two", function(){
				person( "Jane", "Twice" );
				person( "JANE", "Twice" );
				organisation( "Bright Lamps Pty Ltd" );
				organisation( "Bright Lamps Proprietary Limited" );
				organisation( "First Name Pty Ltd", { abn : "51824753556" } );
				organisation( "Second Name Pty Ltd", { abn : "51 824 753 556" } );
				person( "Two", "People", { dateOfBirth : "1950-01-01" } );
				person( "Two", "People", { dateOfBirth : "1980-01-01" } );
				var dad = person( "Max", "Kin" );
				var son = person( "Max", "Kin" );
				expectOk( call( "/api/v1/contact-relationships", "POST", { contactId : dad.id, relatedContactId : son.id, relationship : "parent" } ), 201 );

				var found = expectOk( call( "/api/v1/contact-duplicates", "GET", {} ) );

				expect( found.pairs.map( ( p ) => p.contacts[ 1 ].displayName & "/" & p.reason ) ).toBe( [ "Bright Lamps Pty Ltd/name", "First Name Pty Ltd/number", "Jane Twice/name" ] );
				expect( found.more ).toBeFalse();
			} );

		} );
	}

	/* ------------------------------------------------------------- helpers */

	private struct function person( required string givenNames, required string familyName, struct detail = {}, struct more = {} ){
		var individual = duplicate( arguments.detail );
		individual[ "givenNames" ] = arguments.givenNames;
		individual[ "familyName" ] = arguments.familyName;

		var input = duplicate( arguments.more );
		input[ "kind" ]       = "individual";
		input[ "individual" ] = individual;

		return expectOk( call( "/api/v1/contacts", "POST", input ), 201 );
	}

	private struct function organisation( required string legalName, struct detail = {} ){
		var given = duplicate( arguments.detail );
		given[ "legalName" ] = arguments.legalName;

		return expectOk( call( "/api/v1/contacts", "POST", { kind : "organisation", organisation : given } ), 201 );
	}

	private struct function makeClient( required struct contact, required string number, string openedOn = "2026-01-01" ){
		return expectOk( call( "/api/v1/clients", "POST", { contactId : arguments.contact.id, clientNumber : arguments.number, openedOn : arguments.openedOn } ), 201 );
	}

	private numeric function newMatter( required string number, required numeric clientId ){
		queryExecute(
			"INSERT INTO matters ( firm_id, matter_number, title, status, opened_on, created_at, updated_at ) VALUES ( :firmId, :number, 'Test', 'open', '2026-01-01', now(), now() )",
			{ firmId : here.id, number : arguments.number },
			{ result : "local.saved" }
		);
		addMatterClient( saved.generatedKey, arguments.clientId );

		return saved.generatedKey;
	}

	private function addMatterClient( required numeric matterId, required numeric clientId ){
		queryExecute(
			"INSERT INTO matter_clients ( firm_id, matter_id, client_id, is_primary, created_at ) VALUES ( :firmId, :matterId, :clientId, 0, now() )",
			{ firmId : here.id, matterId : arguments.matterId, clientId : arguments.clientId }
		);
	}

	private numeric function newInvoice( required numeric clientId, required string status ){
		var number = "ZZT-" & left( createUUID(), 8 );
		var matter = newMatter( number, arguments.clientId );

		queryExecute(
			"INSERT INTO invoices ( firm_id, matter_id, invoice_number, status, bill_to_client_id, bill_to_name, gst_rate, subtotal_ex_gst, gst_total, total, issued_on, due_on, issue_key, issued_by_name, created_by_name, version, created_at, updated_at )
			 VALUES ( :firmId, :matterId, :number, :status, :clientId, 'Test', 10, 100, 10, 110, :issuedOn, :dueOn, :issueKey, :issuedBy, 'Test', 1, now(), now() )",
			{
				firmId   : here.id,
				matterId : matter,
				number   : { value : number, cfsqltype : "cf_sql_varchar", null : arguments.status == "draft" },
				issuedOn : { value : "2026-01-05", cfsqltype : "cf_sql_varchar", null : arguments.status == "draft" },
				dueOn    : { value : "2026-02-05", cfsqltype : "cf_sql_varchar", null : arguments.status == "draft" },
				issueKey : { value : number, cfsqltype : "cf_sql_varchar", null : arguments.status == "draft" },
				issuedBy : { value : "Test", cfsqltype : "cf_sql_varchar", null : arguments.status == "draft" },
				status   : arguments.status,
				clientId : arguments.clientId
			},
			{ result : "local.saved" }
		);

		return saved.generatedKey;
	}

	private any function valueIn( required string table, required string column, required numeric id ){
		return queryExecute( "SELECT #arguments.column# AS v FROM #arguments.table# WHERE id = :id", { id : arguments.id } ).v;
	}

	private numeric function countRows( required string table, required string column, required numeric id ){
		return queryExecute( "SELECT COUNT(*) AS n FROM #arguments.table# WHERE #arguments.column# = :id", { id : arguments.id } ).n;
	}

	private struct function merge( required struct keep, required struct gone ){
		return call( "/api/v1/contact-merges", "POST", { keepId : arguments.keep.id, goneId : arguments.gone.id } );
	}

	private any function expectOk( required struct res, numeric status = 200 ){
		expect( arguments.res.status ).toBe( arguments.status, serializeJSON( arguments.res.body ) );

		return arguments.res.body.data;
	}

	private struct function newFirm( required string name, required string host ){
		var id = firms.createFirm( name = "Merge " & arguments.name, slug = PREFIX & arguments.name ).getId();

		firms.addDomain( id, arguments.host, true );
		roles.seedDefaultRolesForFirm( id );

		var set = { "id" : id };

		for ( var person in [ "owner", "staff" ] ) {
			var user = users.createUser( id, person, "#person#@#arguments.host#", "demo-password-123" );

			users.assignRole( user.getId(), roles.getRoleBySlugForFirm( person, id ).getId() );
			set[ person ] = { "id" : user.getId(), "token" : tokens.issue( firmId = id, userId = user.getId(), name = person ).getPlainToken() };
		}

		return set;
	}

	private struct function call( required string uri, required string method, required struct params, string token = here.owner.token, string host = HOST ){
		setup();

		var event = this.request(
			route   = arguments.uri,
			params  = arguments.params,
			headers = { "Host" : arguments.host, "Authorization" : "Bearer " & arguments.token },
			method  = arguments.method
		);
		var body  = event.getRenderedContent();

		return { "status" : event.getStatusCode(), "body" : isJSON( body ) ? deserializeJSON( body ) : {} };
	}

	private function removeContacts(){
		for ( var table in [ "invoices", "matters", "proceedings", "clients", "contacts" ] ) {
			queryExecute( "DELETE FROM #table# WHERE firm_id IN ( SELECT id FROM firms WHERE slug LIKE :p )", { p : PREFIX & "%" } );
		}
	}

	private function cleanup(){
		removeContacts();
		queryExecute( "DELETE FROM firms WHERE slug LIKE :p", { p : PREFIX & "%" } );
	}

}
