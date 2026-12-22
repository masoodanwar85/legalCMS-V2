/**
 * Importing a firm's existing records: preview, duplicates, saving, undo, and
 * who may do it.
 *
 * Uploads go over real HTTP (multipart cannot be mocked), with the `Host`
 * header choosing the firm. Everything else goes through the mocked request.
 *
 * Every person, business and number is invented.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-imports-";

	variables.PEOPLE_HEADS = [ "Type", "Given name", "Family name", "Date of birth", "Organisation name", "ABN", "Email", "Mobile", "Client?", "Client number", "Client since", "Client until", "Other names", "Postcode" ];
	variables.MATTER_HEADS = [ "Matter number", "Title", "Client", "Matter type", "Responsible lawyer", "Opened on", "Status", "Other side", "Restricted?" ];

	function beforeAll(){
		super.beforeAll();
		variables.tokens         = getInstance( "ApiTokenService@core" );
		variables.firms          = getInstance( "FirmService@core" );
		variables.users          = getInstance( "UserService@core" );
		variables.roles          = getInstance( "RoleService@core" );
		variables.contactService = getInstance( "ContactService@clients" );
		variables.clientService  = getInstance( "ClientService@clients" );
		variables.matterService  = getInstance( "MatterService@matters" );
		variables.setupService   = getInstance( "SetupService@setup" );
		variables.staffRecords   = getInstance( "StaffRepository@core" );
		variables.writer         = getInstance( "XlsxWriter@imports" );
		variables.importService  = getInstance( "ImportService@imports" );
		variables.importRows     = getInstance( "DataImportRepository@imports" );
		variables.work           = getTempDirectory() & "zzt-imports-" & createUUID() & "/";
		directoryCreate( work );
		cleanup();
		variables.made = 0;
	}

	function afterAll(){
		cleanup();

		if ( directoryExists( work ) ) {
			directoryDelete( work, true );
		}

		super.afterAll();
	}

	function run(){
		describe( "Imports", function(){

			beforeEach( function( currentSpec ){
				setup();
				// A firm of its own for each spec: an import is about the whole firm.
				variables.here = newFirm();
			} );

			describe( "the template", function(){

				it( "offers the firm's own matter types and staff, and can be uploaded back", function(){
					var type = matterType( here, "Probate application" );
					var got  = download( here.owner.token, here.host );

					expect( got.status ).toBe( 200 );
					expect( got.disposition ).toInclude( "legalcms-import.xlsx" );

					var path = work & createUUID() & ".xlsx";
					fileWrite( path, got.bytes );

					var book = getInstance( "XlsxReader@imports" ).read( path );

					expect( book.sheets.map( ( s ) => s.name ) ).toBe( [ "How to fill this in", "People and organisations", "Open matters", "Lists" ] );
					expect( serializeJSON( book.sheets[ 4 ].rows ) ).toInclude( "Probate application" );
					expect( serializeJSON( book.sheets[ 4 ].rows ) ).toInclude( "Lena Lawyer" );

					var empty = upload( path, here.owner.token, here.host );

					expect( empty.status ).toBe( 422 );
					expect( empty.body.error.message ).toInclude( "no rows" );
				} );

			} );

			describe( "preview", function(){

				it( "says what would be added and saves none of it", function(){
					var shown = preview( here, [ jane(), acme(), [ "Person", "Olive", "Opponent" ] ], [ estate() ] );

					expect( shown.ready ).toBeTrue( serializeJSON( shown ) );
					expect( shown.counts.contacts ).toBe( 3 );
					expect( shown.counts.clients ).toBe( 2 );
					expect( shown.counts.formerClients ).toBe( 1 );
					expect( shown.counts.matters ).toBe( 1 );
					expect( shown.people[ 1 ] ).notToHaveKey( "work" );
					expect( countOf( "contacts", here.id ) ).toBe( 0 );
					expect( countOf( "clients", here.id ) ).toBe( 0 );
					expect( countOf( "matters", here.id ) ).toBe( 0 );
				} );

				it( "keeps a file whose rows are longer than 64,000 characters", function(){
					var people = [];

					for ( var n = 1; n <= 200; n++ ) {
						people.append( [ "Person", "Given#n#", "Family#n#" ] );
					}

					// A datasource without `clob` would cut the stored rows short here.
					expect( preview( here, people, [] ).counts.contacts ).toBe( 200 );
				} );

				it( "gives every mistake in a row, with the row it is on", function(){
					var shown = preview(
						here,
						[
							jane(),
							[ "Robot", "Rob", "Bot" ],
							[ "Person", "", "Nemo", "31/02/1960", "", "", "not-an-email", "12" ],
							[ "Organisation", "", "", "", "Bad Number Pty Ltd", "12345678901" ],
							[ "Person", "Ned", "Number", "", "", "", "", "", "Yes", "C100" ]
						],
						[
							[ "M1", "", "C100", "", "", "" ],
							[ "M1", "Wrong", "Nobody Known", "No Such Type", "Nobody", "1/2/2024", "Closed", "Ghost" ],
							[ "M1", "Fine", "C100", "", "", "1/2/2024" ],
							[ "M1", "Same number", "C100", "", "", "1/2/2024" ]
						]
					);
					var said = ( rows, n ) => arrayToList( rows[ n ].problems, "|" );

					expect( shown.ready ).toBeFalse();
					expect( shown.people[ 2 ].row ).toBe( 3 );
					expect( said( shown.people, 2 ) ).toInclude( "Type: use Person or Organisation" );
					expect( said( shown.people, 3 ) ).toInclude( "Date of birth" );
					expect( said( shown.people, 3 ) ).toInclude( "not-an-email" );
					expect( said( shown.people, 3 ) ).toInclude( "Phone 1" );
					expect( said( shown.people, 4 ) ).toInclude( "not a valid ABN" );
					expect( said( shown.people, 5 ) ).toInclude( "C100 is also on row 2" );
					expect( said( shown.matters, 1 ) ).toInclude( "Title: this is required" );
					expect( said( shown.matters, 1 ) ).toInclude( "Opened on: this is required" );
					expect( said( shown.matters, 2 ) ).toInclude( "nobody called ""Nobody Known""" );
					expect( said( shown.matters, 2 ) ).toInclude( "No Such Type" );
					expect( said( shown.matters, 2 ) ).toInclude( "Responsible lawyer" );
					expect( said( shown.matters, 2 ) ).toInclude( "closed matters are not imported" );
					expect( said( shown.matters, 2 ) ).toInclude( "Ghost" );
					expect( said( shown.matters, 4 ) ).toInclude( "is also on row" );

					// And it cannot be pushed through.
					expect( start( here, shown.id ).status ).toBe( 422 );
					expect( countOf( "contacts", here.id ) ).toBe( 0 );
				} );

				it( "refuses an open matter for a former client or someone who is not one", function(){
					var shown = preview(
						here,
						[ acme(), [ "Person", "Olive", "Opponent" ] ],
						[ [ "", "For a former client", "Acme Widgets Pty Ltd", "", "", "1/2/2024" ], [ "", "For a contact", "Olive Opponent", "", "", "1/2/2024" ] ]
					);

					expect( shown.matters[ 1 ].problems[ 1 ] ).toInclude( "former client" );
					expect( shown.matters[ 2 ].problems[ 1 ] ).toInclude( "not marked as a client" );
				} );

				it( "refuses files that are not the filled template", function(){
					var text = work & "notes.xlsx";
					fileWrite( text, "not a workbook" );

					expect( upload( text, here.owner.token, here.host ).status ).toBe( 422 );
					expect( upload( workbook( [ { name : "Sheet1", rows : [ [ "Name" ], [ "Jane" ] ] } ] ), here.owner.token, here.host ).status ).toBe( 422 );
					expect( upload( workbook( [ { name : "People and organisations", rows : [ [ "Given name" ], [ "Jane" ] ] } ] ), here.owner.token, here.host ).body.error.message ).toInclude( "Type" );
				} );

			} );

			describe( "duplicates", function(){

				it( "asks about someone already here, by name, email, phone or ABN", function(){
					contactService.create( here.id, { kind : "individual", individual : { givenNames : "Jane", familyName : "Citizen" } } );
					contactService.create( here.id, { kind : "individual", individual : { givenNames : "Other", familyName : "Name" }, emails : [ { email : "SHARED@example.test" } ], phones : [ { number : "+61 412 000 111" } ] } );

					var shown = preview( here, [
						jane(),
						[ "Person", "Eve", "Email", "", "", "", "shared@example.test" ],
						[ "Person", "Phil", "Phone", "", "", "", "", "0412 000 111" ],
						[ "Person", "New", "Person" ]
					], [] );

					expect( shown.ready ).toBeFalse();
					expect( shown.counts.undecided ).toBe( 3 );
					expect( shown.people[ 1 ].matches[ 1 ].reasons ).toBe( [ "same name" ] );
					expect( shown.people[ 2 ].matches[ 1 ].reasons ).toBe( [ "same email" ] );
					expect( shown.people[ 3 ].matches[ 1 ].reasons ).toBe( [ "same phone" ] );
					expect( shown.people[ 4 ].outcome ).toBe( "create" );
					expect( start( here, shown.id ).status ).toBe( 422 );
				} );

				it( "uses the record that is here when it is the same person, changing nothing on it", function(){
					var before = contactService.create( here.id, { kind : "individual", individual : { givenNames : "Jane", familyName : "Citizen", occupation : "Baker" } } );
					var shown  = preview( here, [ jane() ], [ [ "", "Her will", "C100", "", "", "1/2/2024" ] ] );

					shown = decide( here, shown.id, { people : { "2" : { choice : "same", match : "contact:#before.id#" } } } );
					expect( shown.ready ).toBeTrue( serializeJSON( shown ) );
					finish( here, shown.id );

					var after = contactService.get( here.id, before.id );

					expect( countOf( "contacts", here.id ) ).toBe( 1 );
					expect( after.version ).toBe( before.version );
					expect( after.individual.occupation ).toBe( "Baker" );
					expect( after.emails ).toBeEmpty();
					expect( after.client.clientNumber ).toBe( "C100" );
				} );

				it( "still minds an unreadable client date once the row is someone here", function(){
					var before = contactService.create( here.id, { kind : "individual", individual : { givenNames : "Jane", familyName : "Citizen" } } );
					var shown  = preview( here, [ [ "Person", "Jane", "Citizen", "", "", "", "", "", "Yes", "", "3/4/19" ] ], [] );

					shown = decide( here, shown.id, { people : { "2" : { choice : "same", match : "contact:#before.id#" } } } );
					expect( shown.people[ 1 ].problems[ 1 ] ).toInclude( "Client since" );
				} );

				it( "says what to do about an address with no street", function(){
					var shown = preview( here, [ [ "Person", "Jane", "Citizen", "", "", "", "", "", "", "", "", "", "", "0800" ] ], [] );

					expect( shown.people[ 1 ].problems ).toBe( [ "Address: add the street or PO box, or empty the other address columns." ] );
				} );

				it( "asks about two rows that look like one person, and makes one of them", function(){
					var shown = preview( here, [ jane(), [ "Person", "Jane", "Citizen", "", "", "", "", "", "Yes", "C555" ] ], [ [ "", "Under the second number", "C555", "", "", "1/2/2024" ] ] );

					expect( shown.people[ 2 ].outcome ).toBe( "decide" );
					expect( shown.people[ 2 ].matches[ 1 ].key ).toBe( "row:2" );

					shown = decide( here, shown.id, { people : { "3" : { choice : "same", match : "row:2" } } } );
					expect( shown.people[ 2 ].notes[ 1 ] ).toInclude( "C555 is not kept" );
					finish( here, shown.id );

					expect( countOf( "contacts", here.id ) ).toBe( 1 );
					expect( countOf( "clients", here.id ) ).toBe( 1 );
					expect( countOf( "matters", here.id ) ).toBe( 1 );
				} );

				it( "makes a second record when they are different people", function(){
					contactService.create( here.id, { kind : "individual", individual : { givenNames : "Jane", familyName : "Citizen" } } );

					var shown = decide( here, preview( here, [ jane() ], [] ).id, { people : { "2" : { choice : "different" } } } );

					finish( here, shown.id );
					expect( countOf( "contacts", here.id ) ).toBe( 2 );
				} );

				it( "will not take a match that is not one, or another firm's contact", function(){
					var other   = newFirm();
					var theirs  = contactService.create( other.id, { kind : "individual", individual : { givenNames : "Jane", familyName : "Citizen" } } );
					var shown   = preview( here, [ jane() ], [] );

					// The other firm's identical Jane is not even a likeness.
					expect( shown.people[ 1 ].matches ).toBeEmpty();

					shown = decide( here, shown.id, { people : { "2" : { choice : "same", match : "contact:#theirs.id#" } } } );
					expect( shown.people[ 1 ].outcome ).toBe( "create" );
					finish( here, shown.id );
					expect( countOf( "contacts", here.id ) ).toBe( 1 );
					expect( countOf( "clients", other.id ) ).toBe( 0 );

					var bad = call( "/api/v1/data-imports/#preview( here, [ [ "Person", "A", "B" ] ], [] ).id#/decide", "POST", { people : { "99" : { choice : "skip" } } }, here.owner.token, here.host );
					expect( bad.status ).toBe( 422 );
				} );

				it( "says why a matter cannot go in when its client's row is left out", function(){
					var shown = decide( here, preview( here, [ jane() ], [ [ "", "Hers", "Jane Citizen", "", "", "1/2/2024" ] ] ).id, { people : { "2" : { choice : "skip" } } } );

					expect( shown.matters[ 1 ].problems[ 1 ] ).toInclude( "being left out" );
				} );

				it( "keeps decisions for unchanged rows when a corrected file replaces the first", function(){
					contactService.create( here.id, { kind : "individual", individual : { givenNames : "Jane", familyName : "Citizen" } } );

					var first = preview( here, [ [ "Person", "Bad", "Row", "99/99/1960" ], jane() ], [] );
					decide( here, first.id, { people : { "3" : { choice : "different" } } } );

					// Corrected, and Jane has moved up a row.
					var second = preview( here, [ jane(), [ "Person", "Bad", "Row", "1/1/1960" ] ], [] );

					expect( second.people[ 1 ].choice ).toBe( "different" );
					expect( second.ready ).toBeTrue();
					expect( call( "/api/v1/data-imports/#first.id#", "GET", {}, here.owner.token, here.host ).status ).toBe( 404 );
				} );

			} );

			describe( "importing", function(){

				it( "makes the contacts, clients and matters, with the firm's own numbers", function(){
					var type  = matterType( here, "Probate application" );
					var shown = preview(
						here,
						[ jane(), acme(), [ "Person", "Olive", "Opponent" ], [ "Person", "Nora", "Nonumber", "", "", "", "", "", "Yes" ] ],
						[
							[ "M00041", "Estate of J Citizen", "C100; Nora Nonumber", "Probate application", "Lena Lawyer", "3/2/2021", "On hold", "Olive Opponent" ],
							[ "", "No number yet", "Nora Nonumber", "", "", "2024-05-06" ]
						]
					);
					var done = finish( here, shown.id );

					expect( done.counts.matters ).toBe( 2 );
					expect( done ).notToHaveKey( "people" );

					var clients = clientService.list( here.id, {}, 50, 0 );
					var byName  = {};
					clients.each( ( c ) => { byName[ c.contactName ] = c; } );

					expect( byName[ "Jane Citizen" ].clientNumber ).toBe( "C100" );
					expect( byName[ "Jane Citizen" ].openedOn ).toBe( "2019-07-01" );
					expect( byName[ "Acme Widgets Pty Ltd" ].status ).toBe( "former" );
					expect( byName[ "Acme Widgets Pty Ltd" ].closedOn ).toBe( "2015-06-30" );
					// Past the highest old number, not back at 1.
					expect( byName[ "Nora Nonumber" ].clientNumber ).toBe( "C00101" );

					var matters = matterService.list( here.id, here.ownerUser, {}, 50, 0 );
					expect( matters.len() ).toBe( 2 );

					var matter = matterNamed( here, "Estate of J Citizen" );

					expect( matter.matterNumber ).toBe( "M00041" );
					expect( matter.origin ).toBe( "import" );
					expect( matter.enquiryId ).toBe( "" );
					expect( matter.status ).toBe( "on_hold" );
					expect( matter.openedOn ).toBe( "2021-02-03" );
					expect( matter.matterTypeId ).toBe( type.id );
					expect( matter.practiceAreaId ).toBe( type.practiceAreaId );
					expect( matter.clients.len() ).toBe( 2 );
					expect( matter.clients[ 1 ].name ).toBe( "Jane Citizen" );
					expect( matter.participants[ 1 ].name ).toBe( "Olive Opponent" );
					expect( matter.team[ 1 ].role ).toBe( "responsible" );
					expect( matter.timeline[ 1 ].summary ).toInclude( "No conflict check is recorded here" );
					expect( matterNamed( here, "No number yet" ).matterNumber ).toBe( "M00042" );

					// The next one made by hand carries on.
					expect( setupService.nextNumber( here.id, "client" ) ).toBe( "C00102" );
					expect( setupService.nextNumber( here.id, "matter" ) ).toBe( "M00043" );
				} );

				it( "needs the person to confirm the firm already acts, when there are matters", function(){
					var shown   = preview( here, [ jane() ], [ [ "", "Hers", "C100", "", "", "1/2/2024" ] ] );
					var refused = call( "/api/v1/data-imports/#shown.id#/run", "POST", {}, here.owner.token, here.host );

					expect( refused.status ).toBe( 422 );
					expect( refused.body.error.fieldErrors ).toHaveKey( "confirmActing" );
					expect( countOf( "contacts", here.id ) ).toBe( 0 );
				} );

				it( "logs each record, and lets go of the file's contents", function(){
					var shown = preview( here, [ jane() ], [] );
					finish( here, shown.id );

					expect( logCount( here.id, "create", "contact" ) ).toBe( 1 );
					expect( logCount( here.id, "create", "client" ) ).toBe( 1 );
					expect( queryExecute( "SELECT rows_json, decisions_json FROM data_imports WHERE id = :id", { id : shown.id } ).rows_json ).toBe( "" );
				} );

				it( "saves nothing at all when one record fails", function(){
					var shown = preview( here, [ jane(), acme() ], [ [ "", "Hers", "C100", "", "", "1/2/2024" ] ] );
					var key   = createUUID();

					importRows.change( here.id, shown.id, { "status" : "running", "run_key" : key, "confirmed_acting" : 1 } );

					var broken  = prepareMock( importService );

					broken.$property( propertyName = "matterService", mock = createStub().$( method = "bringOver", throwException = true, throwType = "Matters.InvalidMatter", throwMessage = "Broken on purpose." ) );

					try {
						importService.run( here.id, here.ownerUser, shown.id, key, 0 );
					} finally {
						broken.$property( propertyName = "matterService", mock = matterService );
					}

					expect( countOf( "contacts", here.id ) ).toBe( 0 );
					expect( countOf( "clients", here.id ) ).toBe( 0 );
					expect( logCount( here.id, "create", "contact" ) ).toBe( 0 );
					expect( queryExecute( "SELECT COUNT(*) AS n FROM data_import_records WHERE import_id = :id", { id : shown.id } ).n ).toBe( 0 );

					var after = show( here, shown.id );
					expect( after.status ).toBe( "preview" );
					expect( after.error ).toInclude( "Nothing was saved" );
					expect( after.error ).toInclude( "Broken on purpose" );

					// And it can be tried again.
					finish( here, shown.id );
					expect( countOf( "matters", here.id ) ).toBe( 1 );
				} );

				it( "lets others take numbers while it runs", function(){
					var shown = preview( here, [ [ "Person", "Nora", "Nonumber", "", "", "", "", "", "Yes" ], [ "Person", "Ned", "Nonumber", "", "", "", "", "", "Yes" ] ], [] );

					expect( setupService.reserveNumbers( here.id, "client", [ "C00010", "7" ], 2 ) ).toBe( [ "C00011", "C00012" ] );
					finish( here, shown.id );
					expect( clientService.list( here.id, {}, 50, 0 ).map( ( c ) => c.clientNumber ).sort( "text" ) ).toBe( [ "C00013", "C00014" ] );
					expect( setupService.reserveNumbers( here.id, "client", [ "3" ], 0 ) ).toBeEmpty();
					expect( setupService.nextNumber( here.id, "client" ) ).toBe( "C00015" );
				} );

				it( "opens no matter that nobody confirmed, even if a choice changes on the way", function(){
					var shown = preview( here, [ jane() ], [ [ "", "Hers", "C100", "", "", "1/2/2024" ] ] );
					var key   = createUUID();

					importRows.change( here.id, shown.id, { "status" : "running", "run_key" : key, "confirmed_acting" : 0 } );
					importService.run( here.id, here.ownerUser, shown.id, key, 0 );

					expect( countOf( "matters", here.id ) ).toBe( 0 );
					expect( show( here, shown.id ).error ).toInclude( "Confirm that the firm" );
				} );

				it( "can be changed, replaced or thrown away after its server died", function(){
					var id = preview( here, [ jane() ], [] ).id;
					var die = () => queryExecute( "UPDATE data_imports SET status = 'running', run_key = 'dead', updated_at = '2020-01-01' WHERE id = :id", { id : id } );

					die();
					expect( decide( here, id, { people : { "2" : { choice : "skip" } } } ).status ).toBe( "preview" );
					die();
					expect( call( "/api/v1/data-imports/#id#", "DELETE", {}, here.owner.token, here.host ).status ).toBe( 204 );
					expect( countOf( "data_imports", here.id ) ).toBe( 0 );
				} );

				it( "does not wait for another run before saying there is one", function(){
					var second = person( here, "Second", "owner" );
					var first  = preview( here, [ jane() ], [] ).id;
					var other  = upload( peopleBook( [ acme() ], [] ), second.token, here.host ).body.data.id;

					importRows.change( here.id, first, { "status" : "running", "run_key" : createUUID() } );

					var answer = call( "/api/v1/data-imports/#other#/run", "POST", {}, second.token, here.host );
					expect( answer.status ).toBe( 409 );
					expect( answer.body.error.message ).toInclude( "Another import is being saved" );
				} );

				it( "runs once, however often it is asked", function(){
					var shown = preview( here, [ jane() ], [] );
					start( here, shown.id );
					start( here, shown.id );
					waitFor( here, shown.id );

					expect( countOf( "contacts", here.id ) ).toBe( 1 );
					expect( start( here, shown.id ).status ).toBe( 409 );

					// A run that lost its place does nothing.
					importService.run( here.id, here.ownerUser, shown.id, createUUID(), 0 );
					expect( countOf( "contacts", here.id ) ).toBe( 1 );
				} );

				it( "shows a restricted matter only to the importer and its lawyer", function(){
					var colleague = person( here, "Colleague", "staff" );
					finish( here, preview( here, [ jane() ], [ [ "", "Quiet one", "C100", "", "Lena Lawyer", "1/2/2024", "", "", "Yes" ] ] ).id );

					expect( matterService.list( here.id, here.ownerUser, {}, 50, 0 ).len() ).toBe( 1 );
					expect( matterService.list( here.id, { id : here.lawyer.id, name : "Lena" }, {}, 50, 0 ).len() ).toBe( 1 );
					expect( matterService.list( here.id, { id : colleague.id, name : "Colleague" }, {}, 50, 0 ) ).toBeEmpty();
				} );

				it( "warns when the same file is imported twice", function(){
					var people  = [ jane() ];
					var matters = [ [ "", "Hers", "Jane Citizen", "", "", "1/2/2024" ] ];

					finish( here, preview( here, people, matters ).id );

					var again = preview( here, people, matters );

					// One question, not a list of mistakes that come from not having answered it.
					expect( again.people[ 1 ].outcome ).toBe( "decide", serializeJSON( again ) );
					expect( again.counts.problems ).toBe( 0 );

					var held = again.people[ 1 ].matches[ 1 ].key;

					expect( decide( here, again.id, { people : { "2" : { choice : "different" } } } ).people[ 1 ].problems[ 1 ] ).toInclude( "C100 already belongs to Jane Citizen" );

					again = decide( here, again.id, { people : { "2" : { choice : "same", match : held } } } );
					expect( again.matters[ 1 ].outcome ).toBe( "decide" );
					expect( again.matters[ 1 ].matches[ 1 ].label ).toInclude( "Matter M" );
				} );

			} );

			describe( "undo", function(){

				it( "takes out what the import made and nothing else", function(){
					var kept = contactService.create( here.id, { kind : "individual", individual : { givenNames : "Kept", familyName : "Contact" } } );
					var id   = preview( here, [ jane(), acme(), [ "Person", "Kept", "Contact", "", "", "", "", "", "Yes" ] ], [ [ "", "Hers", "C100", "", "Lena Lawyer", "1/2/2024", "", "Kept Contact", "Yes" ] ] ).id;

					decide( here, id, { people : { "4" : { choice : "same", match : "contact:#kept.id#" } } } );
					finish( here, id );
					expect( countOf( "clients", here.id ) ).toBe( 3 );

					var undone = undo( here, id );

					expect( undone.status ).toBe( 200, serializeJSON( undone.body ) );
					expect( undone.body.data.status ).toBe( "undone" );
					expect( countOf( "contacts", here.id ) ).toBe( 1 );
					expect( countOf( "clients", here.id ) ).toBe( 0 );
					expect( countOf( "matters", here.id ) ).toBe( 0 );
					expect( contactService.get( here.id, kept.id ).displayName ).toBe( "Kept Contact" );
					expect( logCount( here.id, "delete", "contact" ) ).toBe( 2 );
					expect( undo( here, id ).status ).toBe( 409 );

					// Its numbers are free again.
					finish( here, preview( here, [ jane() ], [] ).id );
				} );

				it( "is refused once a record has been changed", function(){
					var id = imported();
					var c  = contactService.list( here.id, {}, 1, 0 )[ 1 ];

					contactService.update( here.id, c.id, c.version, { notes : "Rang today." } );
					refusedBecause( id, "changed" );
				} );

				it( "is refused once work hangs off a matter", function(){
					var id     = imported();
					var matter = matterNamed( here, "Hers" );

					expect( call( "/api/v1/matter-events", "POST", { matterId : matter.id, summary : "A note", body : "A note" }, here.owner.token, here.host ).status ).toBe( 201 );
					refusedBecause( id, "matter events" );
				} );

				it( "is refused once an enquiry names one of its people, or another import uses them", function(){
					var id = imported();
					var c  = contactService.list( here.id, { q : "Jane" }, 1, 0 )[ 1 ];

					getInstance( "IntakeService@clients" ).create( here.id, { parties : [ { givenNames : "Jane", familyName : "Citizen", contactId : c.id } ] } );
					refusedBecause( id, "enquiry parties" );
				} );

			} );

			describe( "who may", function(){

				it( "is the owner, not staff", function(){
					var clerk = person( here, "Clerk", "staff" );
					var id    = preview( here, [ jane() ], [] ).id;

					expect( call( "/api/v1/data-imports", "GET", {}, "", here.host ).status ).toBe( 401 );
					expect( download( clerk.token, here.host ).status ).toBe( 403 );
					expect( upload( peopleBook( [ jane() ], [] ), clerk.token, here.host ).status ).toBe( 403 );

					for ( var action in [ "", "/decide", "/run", "/undo" ] ) {
						expect( call( "/api/v1/data-imports/#id##action#", len( action ) ? "POST" : "GET", {}, clerk.token, here.host ).status ).toBe( 403 );
					}

					expect( call( "/api/v1/data-imports/#id#", "DELETE", {}, clerk.token, here.host ).status ).toBe( 403 );
				} );

				it( "keeps a preview to the person who uploaded it", function(){
					var second = person( here, "Second", "owner" );
					var id     = preview( here, [ jane() ], [] ).id;

					everythingIsMissing( id, second.token, here.host );
					expect( call( "/api/v1/data-imports", "GET", {}, second.token, here.host ).body.data ).toBeEmpty();

					// Once done, the other owner sees that it was.
					finish( here, id );
					expect( call( "/api/v1/data-imports", "GET", {}, second.token, here.host ).body.data.len() ).toBe( 1 );
				} );

				it( "keeps a preview out of the firm's export", function(){
					var registry = getInstance( "FirmExportRegistry@core" );

					expect( registry.isPrivate( "data_imports", "rows_json" ) ).toBeTrue();
					expect( registry.isPrivate( "data_imports", "decisions_json" ) ).toBeTrue();
					expect( registry.isPrivate( "data_imports", "original_name" ) ).toBeFalse();
				} );

				it( "keeps an import with a restricted matter from being undone by someone shut out of it", function(){
					var second = person( here, "Second", "owner" );
					var id     = preview( here, [ jane() ], [ [ "", "Quiet one", "C100", "", "", "1/2/2024", "", "", "Yes" ] ] ).id;

					finish( here, id );

					expect( call( "/api/v1/data-imports/#id#/undo", "POST", {}, second.token, here.host ).status ).toBe( 409 );
					expect( serializeJSON( call( "/api/v1/data-imports/#id#/undo", "POST", {}, second.token, here.host ).body ) ).notToInclude( "wall" );
					expect( countOf( "matters", here.id ) ).toBe( 1 );
				} );

				it( "never reaches another firm's import", function(){
					var other = newFirm();
					var id    = preview( here, [ jane() ], [] ).id;

					everythingIsMissing( id, other.owner.token, other.host );
					expect( call( "/api/v1/data-imports/#id#", "GET", {}, other.owner.token, here.host ).status ).toBe( 403 );

					finish( here, id );
					everythingIsMissing( id, other.owner.token, other.host );
					expect( countOf( "contacts", here.id ) ).toBe( 1 );
					expect( countOf( "contacts", other.id ) ).toBe( 0 );
				} );

				it( "can be thrown away before it is imported, not after", function(){
					var id = preview( here, [ jane() ], [] ).id;

					expect( call( "/api/v1/data-imports/#id#", "DELETE", {}, here.owner.token, here.host ).status ).toBe( 204 );
					expect( call( "/api/v1/data-imports/#id#", "GET", {}, here.owner.token, here.host ).status ).toBe( 404 );

					var done = imported();
					expect( call( "/api/v1/data-imports/#done#", "DELETE", {}, here.owner.token, here.host ).status ).toBe( 409 );
				} );

			} );
		} );
	}

	/* ------------------------------------------------------------- fixtures */

	private array function jane(){
		return [ "Person", "Jane", "Citizen", "31/01/1960", "", "", "jane@example.test", "0400 000 001", "Yes", "C100", "1/7/2019" ];
	}

	private array function acme(){
		return [ "Organisation", "", "", "", "Acme Widgets Pty Ltd", "51 824 753 556", "", "", "Former", "C042", "1/7/2010", "30/6/2015" ];
	}

	private array function estate(){
		return [ "M00041", "Estate of J Citizen", "Jane Citizen", "", "", "3/2/2021", "", "Olive Opponent" ];
	}

	/** An import that is done: one client with one matter. @return its id */
	private numeric function imported(){
		var id = preview( here, [ jane() ], [ [ "", "Hers", "C100", "", "", "1/2/2024" ] ] ).id;

		finish( here, id );

		return id;
	}

	/** @return { id, host, owner, ownerUser, lawyer }: a firm with an owner, and a lawyer with a login */
	private struct function newFirm(){
		variables.made++;

		var slug = PREFIX & made;
		var firm = firms.createFirm( name = "Imports #made#", slug = slug );

		firms.addDomain( firm.getId(), "#slug#.test", true );
		roles.seedDefaultRolesForFirm( firm.getId() );

		var built = { "id" : firm.getId(), "slug" : slug, "host" : "#slug#.test" };

		built[ "owner" ]     = person( built, "Owner", "owner" );
		built[ "ownerUser" ] = { "id" : built.owner.id, "name" : "Owner" };
		built[ "lawyer" ]    = person( built, "Lena", "staff" );
		staffRecords.insert( built.id, { "userId" : built.lawyer.id, "firstName" : "Lena", "lastName" : "Lawyer", "status" : "active", "isFeeEarner" : true } );

		return built;
	}

	private struct function person( required struct firm, required string name, required string role ){
		var user = users.createUser( arguments.firm.id, arguments.name, "#lCase( arguments.name )#@#arguments.firm.slug#.test", "demo-password-123" );

		users.assignRole( user.getId(), roles.getRoleBySlugForFirm( arguments.role, arguments.firm.id ).getId() );

		return {
			"id"    : user.getId(),
			"token" : tokens.issue( firmId = arguments.firm.id, userId = user.getId(), name = arguments.name ).getPlainToken()
		};
	}

	private struct function matterType( required struct firm, required string name ){
		var area = setupService.create( "practiceArea", arguments.firm.id, { name : "Estates", code : "EST" } );

		return setupService.create( "matterType", arguments.firm.id, { name : arguments.name, code : "PRO", practiceAreaId : area.id } );
	}

	private struct function matterNamed( required struct firm, required string title ){
		return matterService.get( arguments.firm.id, arguments.firm.ownerUser, matterService.list( arguments.firm.id, arguments.firm.ownerUser, { q : arguments.title }, 5, 0 )[ 1 ].id );
	}

	private numeric function countOf( required string table, required numeric firmId ){
		return queryExecute( "SELECT COUNT(*) AS n FROM #arguments.table# WHERE firm_id = :id", { id : arguments.firmId } ).n;
	}

	private numeric function logCount( required numeric firmId, required string action, required string type ){
		return queryExecute(
			"SELECT COUNT(*) AS n FROM api_change_log WHERE firm_id = :id AND action = :action AND resource_type = :type",
			{ id : arguments.firmId, action : arguments.action, type : arguments.type }
		).n;
	}

	/* ---------------------------------------------------------------- steps */

	private string function peopleBook( required array people, required array matters ){
		var sheets = [ { name : "People and organisations", rows : [ PEOPLE_HEADS ].append( arguments.people, true ) } ];

		if ( arguments.matters.len() ) {
			sheets.append( { name : "Open matters", rows : [ MATTER_HEADS ].append( arguments.matters, true ) } );
		}

		return workbook( sheets );
	}

	/** @sheets [ { name, rows : [ [ text ] ] } ] @return the path of an .xlsx */
	private string function workbook( required array sheets ){
		var path = work & createUUID() & ".xlsx";

		fileWrite( path, writer.write( arguments.sheets.map( ( sheet ) => {
			return {
				"name"        : sheet.name,
				"frozen"      : false,
				"columns"     : [ { width : 20, style : "text" } ],
				"rows"        : sheet.rows.map( ( row ) => row.map( ( text ) => { return { "text" : text, "style" : "text" }; } ) ),
				"validations" : []
			};
		} ) ) );

		return path;
	}

	private struct function preview( required struct firm, required array people, required array matters ){
		var answer = upload( peopleBook( arguments.people, arguments.matters ), arguments.firm.owner.token, arguments.firm.host );

		expect( answer.status ).toBe( 201, serializeJSON( answer.body ) );

		return answer.body.data;
	}

	private struct function decide( required struct firm, required numeric id, required struct choices ){
		var answer = call( "/api/v1/data-imports/#arguments.id#/decide", "POST", arguments.choices, arguments.firm.owner.token, arguments.firm.host );

		expect( answer.status ).toBe( 200, serializeJSON( answer.body ) );

		return answer.body.data;
	}

	private struct function start( required struct firm, required numeric id ){
		return call( "/api/v1/data-imports/#arguments.id#/run", "POST", { confirmActing : true }, arguments.firm.owner.token, arguments.firm.host );
	}

	private struct function show( required struct firm, required numeric id ){
		var answer = call( "/api/v1/data-imports/#arguments.id#", "GET", {}, arguments.firm.owner.token, arguments.firm.host );

		expect( answer.status ).toBe( 200, serializeJSON( answer.body ) );

		return answer.body.data;
	}

	private struct function undo( required struct firm, required numeric id ){
		return call( "/api/v1/data-imports/#arguments.id#/undo", "POST", {}, arguments.firm.owner.token, arguments.firm.host );
	}

	/** Start it and wait until it is imported. */
	private struct function finish( required struct firm, required numeric id ){
		var started = start( arguments.firm, arguments.id );

		expect( started.status ).toBe( 202, serializeJSON( started.body ) );

		var done = waitFor( arguments.firm, arguments.id );

		expect( done.status ).toBe( "imported", serializeJSON( done ) );

		return done;
	}

	private struct function waitFor( required struct firm, required numeric id ){
		for ( var n = 1; n <= 100; n++ ) {
			var now = show( arguments.firm, arguments.id );

			if ( now.status != "running" ) {
				return now;
			}
			sleep( 100 );
		}

		return now;
	}

	private function refusedBecause( required numeric id, required string why ){
		var before = countOf( "contacts", here.id );
		var answer = undo( here, arguments.id );

		expect( answer.status ).toBe( 409 );
		expect( answer.body.error.message ).toInclude( arguments.why );
		expect( countOf( "contacts", here.id ) ).toBe( before );
		expect( countOf( "matters", here.id ) ).toBe( 1 );
	}

	private function everythingIsMissing( required numeric id, required string token, required string host ){
		expect( call( "/api/v1/data-imports/#id#", "GET", {}, token, host ).status ).toBe( 404 );
		expect( call( "/api/v1/data-imports/#id#/decide", "POST", { people : { "2" : { choice : "skip" } } }, token, host ).status ).toBe( 404 );
		expect( call( "/api/v1/data-imports/#id#/run", "POST", { confirmActing : true }, token, host ).status ).toBe( 404 );
		expect( call( "/api/v1/data-imports/#id#/undo", "POST", {}, token, host ).status ).toBe( 404 );
		expect( call( "/api/v1/data-imports/#id#", "DELETE", {}, token, host ).status ).toBe( 404 );
	}

	/* ----------------------------------------------------------------- http */

	private struct function upload( required string path, required string token, required string host ){
		var response = {};

		cfhttp( url = "http://127.0.0.1:" & cgi.server_port & "/api/v1/data-imports", method = "post", result = "response", timeout = 60, multipart = true ) {
			cfhttpparam( type = "header", name = "Host", value = arguments.host );
			cfhttpparam( type = "header", name = "Authorization", value = "Bearer " & arguments.token );
			cfhttpparam( type = "file", name = "file", file = arguments.path );
		}

		var content = toString( response.fileContent ?: "" );

		return { "status" : val( response.statusCode ), "body" : isJSON( content ) ? deserializeJSON( content ) : { "raw" : left( content, 500 ) } };
	}

	private struct function download( required string token, required string host ){
		var response = {};

		cfhttp( url = "http://127.0.0.1:" & cgi.server_port & "/api/v1/data-import-template", method = "get", result = "response", timeout = 60, getAsBinary = "yes" ) {
			cfhttpparam( type = "header", name = "Host", value = arguments.host );
			cfhttpparam( type = "header", name = "Authorization", value = "Bearer " & arguments.token );
		}

		var headers = response.responseHeader ?: {};

		return {
			"status"      : val( response.statusCode ),
			"bytes"       : response.fileContent,
			"disposition" : structKeyExists( headers, "Content-Disposition" ) ? toString( headers[ "Content-Disposition" ] ) : ""
		};
	}

	private struct function call( required string uri, required string method, required struct params, required string token, required string host ){
		setup();

		var headers = { "Host" : arguments.host };

		if ( len( arguments.token ) ) {
			headers[ "Authorization" ] = "Bearer " & arguments.token;
		}

		var event = this.request( route = arguments.uri, params = arguments.params, headers = headers, method = arguments.method );
		var body  = event.getRenderedContent();

		return { "status" : event.getStatusCode(), "body" : isJSON( body ) ? deserializeJSON( body ) : {} };
	}

	/** Matters go first, then the firms: see "MySQL limits how many tables one cascade may touch" in AGENTS.md. */
	private function cleanup(){
		queryExecute( "DELETE FROM matters WHERE firm_id IN ( SELECT id FROM firms WHERE slug LIKE :p )", { p : PREFIX & "%" } );
		queryExecute( "DELETE FROM firms WHERE slug LIKE :p", { p : PREFIX & "%" } );
	}

}
