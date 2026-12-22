/**
 * The communication record (plan module B10): emails saved from a file with
 * their attachments, calls and file notes; corrected by a new entry, withdrawn
 * and never deleted, and seen only by people who may see the matter.
 *
 * Uploads and downloads go over real HTTP to the running server (multipart
 * cannot be mocked), with the `Host` header choosing the firm. Everything
 * else goes through the mocked request.
 *
 * Fixtures are invented names and `example.test` addresses.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-communications-";

	function beforeAll(){
		super.beforeAll();
		variables.tokens          = getInstance( "ApiTokenService@core" );
		variables.firms           = getInstance( "FirmService@core" );
		variables.users           = getInstance( "UserService@core" );
		variables.roles           = getInstance( "RoleService@core" );
		variables.intakeService   = getInstance( "IntakeService@clients" );
		variables.conflictService = getInstance( "ConflictService@clients" );
		cleanup();

		variables.firm  = firms.createFirm( name = "Communications One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Communications Two", slug = PREFIX & "two" );
		firms.addDomain( firm.getId(), "#PREFIX#one.test", true );
		firms.addDomain( other.getId(), "#PREFIX#two.test", true );
		roles.seedDefaultRolesForFirm( firm.getId() );
		roles.seedDefaultRolesForFirm( other.getId() );

		variables.owner       = person( firm, "Owner", "owner" );
		variables.clerk       = person( firm, "Clerk", "staff" );
		variables.colleague   = person( firm, "Colleague", "staff" );
		variables.nobody      = person( firm, "Nobody", "" );
		variables.otherOwner  = person( other, "Other", "owner" );
		variables.ownerUser   = { id : owner.id, name : "Owner" };

		variables.samples = expandPath( "/tests/resources/email" ) & "/";
		variables.work    = getTempDirectory() & "zzt-communications-" & createUUID() & "/";
		directoryCreate( work );

		variables.scanSettings = getInstance( "coldbox:moduleSettings:documents" );
		variables.savedScan    = scanSettings.scanCommand;
	}

	function afterAll(){
		scanSettings.scanCommand = savedScan;
		cleanup();

		if ( directoryExists( work ) ) {
			directoryDelete( work, true );
		}

		super.afterAll();
	}

	function run(){
		describe( "Communications", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			describe( "calls and file notes", function(){

				it( "records a call with who it was with, in the firm's own time", function(){
					var matter = openMatter( "Cara Call", "Call test" );
					var made   = call( "/api/v1/communications", "POST", {
						matterId        : matter.id,
						kind            : "call",
						direction       : "incoming",
						occurredAt      : "2026-01-15 14:30",
						subject         : "Changing executors",
						body            : "Wants her sister as executor. I advised signing a new will.",
						durationMinutes : 12,
						participants    : [ { role : "spoke_with", contactId : matter.clients[ 1 ].contactId } ]
					}, clerk.token );

					expect( made.status ).toBe( 201, serializeJSON( made.body ) );

					var entry = made.body.data;

					// Sydney is eleven hours ahead of UTC in January.
					expect( left( entry.occurredAt, 16 ) ).toBe( "2026-01-15T03:30" );
					expect( entry.occurredLocal ).toBe( "2026-01-15 14:30" );
					expect( entry.durationMinutes ).toBe( 12 );
					expect( entry.recordedByName ).toBe( "Clerk" );
					expect( entry.participants.len() ).toBe( 1 );
					expect( entry.participants[ 1 ].name ).toBe( "Cara Call" );

					var listed = call( "/api/v1/communications", "GET", { matterId : matter.id }, clerk.token );

					expect( listed.body.meta.total ).toBe( 1 );
					expect( listed.body.data[ 1 ].excerpt ).toInclude( "sister as executor" );
					expect( listed.body.data[ 1 ] ).notToHaveKey( "body" );

					// The timeline says a call was recorded, never what about.
					var events = call( "/api/v1/matter-events", "GET", { matterId : matter.id }, clerk.token ).body.data;

					expect( events[ 1 ].summary ).toBe( "Phone call recorded" );
					expect( serializeJSON( events ) ).notToInclude( "Changing executors" );
				} );

				it( "refuses what is missing, in the future, or with someone not on the matter", function(){
					var matter   = openMatter( "Fay Fussy", "Refusals" );
					var stranger = openMatter( "Sid Stranger", "Another matter" ).clients[ 1 ].contactId;
					var good     = callOn( matter );
					var refused  = ( change, field ) => {
						var input = duplicate( good );
						structAppend( input, change, true );
						var answer = call( "/api/v1/communications", "POST", input, clerk.token );
						expect( answer.status ).toBe( 422, serializeJSON( answer.body ) );
						expect( answer.body.error.fieldErrors ).toHaveKey( field );
					};

					refused( { kind : "telepathy" }, "kind" );
					refused( { direction : "" }, "direction" );
					refused( { body : " " }, "body" );
					refused( { occurredAt : dateTimeFormat( dateAdd( "d", 2, now() ), "yyyy-mm-dd HH:nn" ) }, "occurredAt" );
					refused( { occurredAt : "2026-02-30 10:00" }, "occurredAt" );
					refused( { durationMinutes : "ten" }, "durationMinutes" );
					refused( { participants : [] }, "participants" );
					refused( { participants : [ { role : "from", name : "Ann" } ] }, "participants" );
					refused( { participants : [ { role : "spoke_with", contactId : stranger } ] }, "participants" );

					expect( call( "/api/v1/communications", "GET", { matterId : matter.id }, clerk.token ).body.meta.total ).toBe( 0 );
				} );

				it( "corrects a typed entry with a new one and keeps both", function(){
					var matter = openMatter( "Cora Correct", "Correction test" );
					var first  = record( callOn( matter, { body : "Agreed a fee of 500" } ) );
					var second = record( callOn( matter, { body : "Agreed a fee of 1,500", correctsId : first.id } ) );

					expect( second.correctsCommunicationId ).toBe( first.id );

					var old = show( first.id, clerk.token );

					expect( old.correctedById ).toBe( second.id );
					expect( old.body ).toBe( "Agreed a fee of 500" );

					// Once only, and only with an entry of the same kind on the same matter.
					expect( call( "/api/v1/communications", "POST", callOn( matter, { correctsId : first.id } ), clerk.token ).status ).toBe( 422 );
					expect( call( "/api/v1/communications", "POST", callOn( matter, { correctsId : second.id, kind : "file_note", participants : [] } ), clerk.token ).status ).toBe( 422 );

					var elsewhere = openMatter( "Ella Elsewhere", "Elsewhere" );

					expect( call( "/api/v1/communications", "POST", callOn( elsewhere, { correctsId : second.id } ), clerk.token ).status ).toBe( 422 );

					// There is no edit and no delete at all.
					expect( function(){
						call( "/api/v1/communications/#first.id#", "PATCH", { body : "x" }, owner.token );
					} ).toThrow();
					expect( function(){
						call( "/api/v1/communications/#first.id#", "DELETE", {}, owner.token );
					} ).toThrow();
				} );

				it( "still records on a closed matter", function(){
					var matter = openMatter( "Clo Closed", "Closed matter" );

					queryExecute( "UPDATE matters SET status = 'closed', closed_on = '2026-01-01' WHERE id = :id", { id : matter.id } );

					expect( call( "/api/v1/communications", "POST", callOn( matter ), clerk.token ).status ).toBe( 201 );
				} );

				it( "finds entries by kind and by words, taking wildcards as they are typed", function(){
					var matter = openMatter( "Sue Search", "Search test" );

					record( callOn( matter, { subject : "Deposit of 50% agreed" } ) );
					record( callOn( matter, { kind : "file_note", subject : "Site visit", participants : [ { role : "present", name : "Quentin Surveyor" } ] } ) );

					var totalFor = ( filters ) => {
						structAppend( filters, { matterId : matter.id } );
						return call( "/api/v1/communications", "GET", filters, clerk.token ).body.meta.total;
					};

					expect( totalFor( {} ) ).toBe( 2 );
					expect( totalFor( { kind : "call" } ) ).toBe( 1 );
					expect( totalFor( { q : "50%" } ) ).toBe( 1 );
					expect( totalFor( { q : "5%d" } ) ).toBe( 0 );
					expect( totalFor( { q : "quentin" } ) ).toBe( 1 );
				} );

			} );

			describe( "emails from a file", function(){

				it( "saves an email with its text, people, original and attachments", function(){
					var matter = openMatter( "Renee Client", "Email test" );
					var known  = matter.clients[ 1 ].contactId;

					queryExecute(
						"INSERT INTO contact_emails (firm_id, contact_id, kind, email, created_at, updated_at) VALUES (:firm, :contact, 'personal', 'renee.client@example.test', NOW(), NOW())",
						{ firm : firm.getId(), contact : known }
					);

					var made = upload( "/api/v1/communication-emails", clerk.token, samples & "incoming.eml", { matterId : matter.id } );

					expect( made.status ).toBe( 201, serializeJSON( made.body ) );

					var entry = made.body.data;

					expect( entry.kind ).toBe( "email" );
					expect( entry.source ).toBe( "imported" );
					expect( entry.direction ).toBe( "incoming" );
					expect( entry.subject ).toBe( "My will #chr( 8211 )# changes to make" );
					expect( left( entry.occurredAt, 19 ) ).toBe( "2026-11-03T22:15:30" );
					expect( entry.body ).toInclude( "leave the caf#chr( 233 )# to Zo#chr( 235 )# instead of Mark, and call me." );
					expect( entry.body ).notToInclude( "alert" );
					expect( entry.participants[ 1 ].role ).toBe( "from" );
					expect( entry.participants[ 1 ].contactId ).toBe( known );
					expect( entry.participants.len() ).toBe( 3 );

					var original = fileNamed( entry, "incoming.eml" );
					var list     = fileNamed( entry, "Ren#chr( 233 )#e list of gifts.pdf" );
					var photos   = fileNamed( entry, "photos.zip" );
					var logo     = fileNamed( entry, "logo.png" );

					expect( original.role ).toBe( "original" );
					expect( list.isKept ).toBeTrue();
					expect( photos.isKept ).toBeFalse();
					expect( photos.notKeptReason ).toInclude( "not accepted" );
					expect( logo.isKept ).toBeFalse();

					// The original comes back byte for byte, and only ever as a download.
					var got = download( original.id, clerk.token );

					expect( got.status ).toBe( 200 );
					expect( hash( got.bytes, "SHA-256" ) ).toBe( hash( fileReadBinary( samples & "incoming.eml" ), "SHA-256" ) );
					expect( got.disposition ).toInclude( "attachment" );
					expect( toString( download( list.id, clerk.token ).bytes ) ).toInclude( "% gifts" );
					expect( download( photos.id, clerk.token ).status ).toBe( 404 );
				} );

				it( "saves an Outlook .msg, and knows an email the firm sent", function(){
					var matter = openMatter( "Olive Outlook", "Outlook test" );

					// Oscar, who sent it, works here.
					users.createUser( firm.getId(), "Oscar", "oscar@example.test", "demo-password-123" );

					var made = upload( "/api/v1/communication-emails", clerk.token, samples & "outlook.msg", { matterId : matter.id } );

					expect( made.status ).toBe( 201, serializeJSON( made.body ) );
					expect( made.body.data.direction ).toBe( "outgoing" );
					expect( made.body.data.subject ).toBe( "Caf#chr( 233 )# lease #chr( 8211 )# survey attached" );
					expect( made.body.data.participants[ 4 ].role ).toBe( "bcc" );
					expect( fileNamed( made.body.data, "Boundary survey.pdf" ).isKept ).toBeTrue();
				} );

				it( "refuses the same email twice on a matter, but not on another", function(){
					var matter = openMatter( "Dee Double", "Duplicates" );
					var second = openMatter( "Tia Twice", "Duplicates two" );
					var path   = "/api/v1/communication-emails";

					expect( upload( path, clerk.token, samples & "incoming.eml", { matterId : matter.id } ).status ).toBe( 201 );

					var again = upload( path, clerk.token, samples & "incoming.eml", { matterId : matter.id } );

					expect( again.status ).toBe( 409 );
					expect( again.body.error.message ).toInclude( "already saved" );
					expect( upload( path, clerk.token, samples & "incoming.eml", { matterId : second.id } ).status ).toBe( 201 );
					expect( call( "/api/v1/communications", "GET", { matterId : matter.id }, clerk.token ).body.meta.total ).toBe( 1 );
				} );

				it( "refuses what is not an email that was sent, and keeps nothing", function(){
					var matter = openMatter( "Nan Notmail", "Not email" );
					var before = storedCount();
					var damaged = work & "damaged.msg";

					fileWrite( damaged, binaryDecode( left( binaryEncode( fileReadBinary( samples & "outlook.msg" ), "hex" ), 4000 ), "hex" ) );

					for ( var path in [
						textFile( "note.eml", "Just some words." ),
						textFile( "draft.eml", "X-Unsent: 1#chr( 10 )#From: a@example.test#chr( 10 )#To: b@example.test#chr( 10 )##chr( 10 )#Hi" ),
						textFile( "undated.eml", "From: a@example.test#chr( 10 )#To: b@example.test#chr( 10 )##chr( 10 )#Hi" ),
						damaged
					] ) {
						var answer = upload( "/api/v1/communication-emails", clerk.token, path, { matterId : matter.id } );

						expect( answer.status ).toBe( 422, getFileFromPath( path ) & serializeJSON( answer.body ) );
						expect( answer.body.error.fieldErrors ).toHaveKey( "file" );
					}

					expect( storedCount() ).toBe( before );
				} );

				it( "keeps nothing of an email that fails the malware scan", function(){
					var matter = openMatter( "Mal Ware", "Malware" );
					var before = storedCount();

					// Through the service: an upload over HTTP reaches the running
					// server's own settings, which a spec cannot change.
					var staged = textFile( "staged-upload", fileRead( samples & "incoming.eml", "utf-8" ) );

					scanSettings.scanCommand = expandPath( "/tests/resources/scanner/found.sh" );

					try {
						expect( function(){
							getInstance( "CommunicationService@communications" ).importEmail(
								firm.getId(),
								{ id : clerk.id, name : "Clerk", zone : "Australia/Sydney", readsWithdrawn : false },
								{ matterId : matter.id },
								{ path : staged, clientFile : "incoming.eml" }
							);
						} ).toThrow( type = "Documents.UnusableFile" );
					} finally {
						scanSettings.scanCommand = savedScan;
					}

					expect( storedCount() ).toBe( before );
					expect( call( "/api/v1/communications", "GET", { matterId : matter.id }, clerk.token ).body.meta.total ).toBe( 0 );
				} );

				it( "cannot be corrected, and its attachment can become a document once", function(){
					var matter = openMatter( "Dot Document", "Documents from email" );
					var entry  = upload( "/api/v1/communication-emails", clerk.token, samples & "outlook.msg", { matterId : matter.id } ).body.data;

					expect( call( "/api/v1/communications", "POST", {
						matterId : matter.id, kind : "email", direction : "incoming", occurredAt : "2026-01-02 10:00", subject : "x", body : "x", correctsId : entry.id,
						participants : [ { role : "from", name : "A" }, { role : "to", name : "B" } ]
					}, clerk.token ).status ).toBe( 422 );

					var survey = fileNamed( entry, "Boundary survey.pdf" );

					expect( call( "/api/v1/communication-files/#survey.id#/document", "POST", { title : { a : 1 } }, clerk.token ).status ).toBe( 422 );

					var saved  = call( "/api/v1/communication-files/#survey.id#/document", "POST", {}, clerk.token );

					expect( saved.status ).toBe( 201, serializeJSON( saved.body ) );
					expect( saved.body.data.title ).toBe( "Boundary survey" );
					expect( saved.body.data.kind ).toBe( "correspondence" );
					expect( saved.body.data.matterId ).toBe( matter.id );
					expect( saved.body.data.versions[ 1 ].files[ 1 ].sizeBytes ).toBe( survey.sizeBytes );
					expect( fileNamed( show( entry.id, clerk.token ), "Boundary survey.pdf" ).documentId ).toBe( saved.body.data.id );
					expect( call( "/api/v1/communication-files/#survey.id#/document", "POST", {}, clerk.token ).status ).toBe( 409 );
					expect( call( "/api/v1/communication-files/#fileNamed( entry, 'outlook.msg' ).id#/document", "POST", {}, clerk.token ).status ).toBe( 422 );

					// A record of its own from then on, so it outlives the entry.
					call( "/api/v1/communications/#entry.id#/withdraw", "POST", { reason : "Wrong matter" }, clerk.token );
					expect( call( "/api/v1/documents/#saved.body.data.id#", "GET", {}, clerk.token ).status ).toBe( 200 );
				} );

				it( "adds a file to an entry, checked as any upload is", function(){
					var matter = openMatter( "Ada Attach", "Attach" );
					var entry  = record( callOn( matter ) );
					var path   = "/api/v1/communications/#entry.id#/attach";
					var added  = upload( path, clerk.token, textFile( "notes.txt", "Handwritten notes" ), {} );

					expect( added.status ).toBe( 201, serializeJSON( added.body ) );
					expect( fileNamed( added.body.data, "notes.txt" ).role ).toBe( "added" );
					expect( upload( path, clerk.token, textFile( "notes.exe", "MZ" ), {} ).status ).toBe( 422 );
				} );

			} );

			describe( "withdrawing", function(){

				it( "hides what it said from staff, keeps it for the owner, and says who and why", function(){
					var matter = openMatter( "Wes Wrong", "Wrong matter" );
					var entry  = upload( "/api/v1/communication-emails", clerk.token, samples & "outlook.msg", { matterId : matter.id } ).body.data;
					var survey = fileNamed( entry, "Boundary survey.pdf" );
					var path   = "/api/v1/communications/#entry.id#/withdraw";

					expect( call( path, "POST", {}, clerk.token ).status ).toBe( 422 );
					// Not someone else's, without the permission.
					expect( call( path, "POST", { reason : "Mine now" }, colleague.token ).status ).toBe( 403 );

					var gone = call( path, "POST", { reason : "Belongs to another client" }, clerk.token );

					expect( gone.status ).toBe( 200, serializeJSON( gone.body ) );

					for ( var token in [ clerk.token, colleague.token ] ) {
						var seen = show( entry.id, token );

						expect( seen.isHidden ).toBeTrue();
						expect( seen.withdrawnReason ).toBe( "Belongs to another client" );
						expect( seen.withdrawnByName ).toBe( "Clerk" );
						expect( serializeJSON( seen ) ).notToInclude( "survey" );
						expect( serializeJSON( seen ) ).notToInclude( "oscar" );
						expect( download( survey.id, token ).status ).toBe( 404 );
						expect( call( "/api/v1/communication-files/#survey.id#/document", "POST", {}, token ).status ).toBe( 404 );
						// Nor does a search give away what it said.
						expect( call( "/api/v1/communications", "GET", { matterId : matter.id, q : "survey" }, token ).body.meta.total ).toBe( 0 );
						expect( call( "/api/v1/communications", "GET", { matterId : matter.id }, token ).body.data[ 1 ].subject ).toBe( "" );
					}

					expect( show( entry.id, owner.token ).body ).toInclude( "survey" );
					expect( download( survey.id, owner.token ).status ).toBe( 200 );
					// Readable by the owner, but not to be put back in front of the staff as a document.
					expect( call( "/api/v1/communication-files/#survey.id#/document", "POST", {}, owner.token ).status ).toBe( 422 );
					expect( call( path, "POST", { reason : "Again" }, owner.token ).status ).toBe( 422 );

					// The same email can be saved here again.
					expect( upload( "/api/v1/communication-emails", clerk.token, samples & "outlook.msg", { matterId : matter.id } ).status ).toBe( 201 );
				} );

				it( "is refused while the matter is on a legal hold", function(){
					var matter = openMatter( "Hal Hold", "Held" );
					var entry  = record( callOn( matter ) );

					expect( call( "/api/v1/legal-holds", "POST", { matterId : matter.id, reason : "A claim is expected" }, owner.token ).status ).toBe( 201 );
					expect( call( "/api/v1/communications/#entry.id#/withdraw", "POST", { reason : "Mistake" }, owner.token ).status ).toBe( 409 );
					expect( show( entry.id, clerk.token ).withdrawnAt ).toBe( "" );
				} );

				it( "of a correction lets the first entry stand, and be corrected again", function(){
					var matter = openMatter( "Rea Redo", "Redo" );
					var first  = record( callOn( matter ) );
					var second = record( callOn( matter, { correctsId : first.id } ) );

					expect( call( "/api/v1/communications/#second.id#/withdraw", "POST", { reason : "Mistake" }, clerk.token ).status ).toBe( 200 );
					expect( show( first.id, clerk.token ).correctedById ).toBe( 0 );
					expect( call( "/api/v1/communications", "POST", callOn( matter, { correctsId : first.id } ), clerk.token ).status ).toBe( 201 );
				} );

			} );

			describe( "who may see them", function(){

				it( "needs a token and the permission", function(){
					var matter = openMatter( "Pam Permission", "Permissions" );
					var entry  = record( callOn( matter ) );

					expect( call( "/api/v1/communications", "GET", { matterId : matter.id } ).status ).toBe( 401 );
					expect( call( "/api/v1/communications", "GET", { matterId : matter.id }, nobody.token ).status ).toBe( 403 );
					expect( call( "/api/v1/communications/#entry.id#", "GET", {}, nobody.token ).status ).toBe( 403 );
					expect( call( "/api/v1/communications", "POST", callOn( matter ), nobody.token ).status ).toBe( 403 );
					expect( upload( "/api/v1/communication-emails", nobody.token, samples & "incoming.eml", { matterId : matter.id } ).status ).toBe( 403 );
				} );

				it( "hides everything behind an ethical wall", function(){
					var matter = openMatter( "Walt Wall", "Walled" );
					var entry  = upload( "/api/v1/communication-emails", owner.token, samples & "outlook.msg", { matterId : matter.id } ).body.data;
					var fileId = fileNamed( entry, "Boundary survey.pdf" ).id;

					expect( call( "/api/v1/matter-access", "POST", { matterId : matter.id, userId : clerk.id, access : "deny" }, owner.token ).status ).toBe( 201 );
					everythingIsMissing( matter, entry, fileId, clerk.token, "#PREFIX#one.test" );
				} );

				it( "never lets another firm read or change them", function(){
					var matter = openMatter( "Fern Firm", "First firm" );
					var entry  = upload( "/api/v1/communication-emails", clerk.token, samples & "outlook.msg", { matterId : matter.id } ).body.data;
					var fileId = fileNamed( entry, "Boundary survey.pdf" ).id;

					everythingIsMissing( matter, entry, fileId, otherOwner.token, "#PREFIX#two.test" );
					// Nor with its token at this firm's address.
					expect( call( "/api/v1/communications/#entry.id#", "GET", {}, otherOwner.token ).status ).toBe( 403 );

					var after = show( entry.id, clerk.token );

					expect( after.withdrawnAt ).toBe( "" );
					expect( after.files.len() ).toBe( entry.files.len() );
				} );

			} );
		} );
	}

	/* ------------------------------------------------------------ helpers */

	/** Every way in answers 404, as for a matter and an entry that do not exist. */
	private function everythingIsMissing( required struct matter, required struct entry, required numeric fileId, required string token, required string host ){
		expect( call( "/api/v1/communications", "GET", { matterId : matter.id }, token, host ).status ).toBe( 404 );
		expect( call( "/api/v1/communications/#entry.id#", "GET", {}, token, host ).status ).toBe( 404 );
		expect( call( "/api/v1/communications", "POST", callOn( matter ), token, host ).status ).toBe( 404 );
		expect( call( "/api/v1/communications/#entry.id#/withdraw", "POST", { reason : "x" }, token, host ).status ).toBe( 404 );
		expect( call( "/api/v1/communication-files/#fileId#/document", "POST", {}, token, host ).status ).toBe( 404 );
		expect( upload( "/api/v1/communication-emails", token, samples & "incoming.eml", { matterId : matter.id }, host ).status ).toBe( 404 );
		expect( upload( "/api/v1/communications/#entry.id#/attach", token, textFile( "a.txt", "a" ), {}, host ).status ).toBe( 404 );
		expect( download( fileId, token, host ).status ).toBe( 404 );
	}

	private struct function callOn( required struct matter, struct change = {} ){
		var input = {
			matterId     : arguments.matter.id,
			kind         : "call",
			direction    : "outgoing",
			occurredAt   : "2026-03-02 09:00",
			subject      : "Progress",
			body         : "Told the client where things are up to.",
			participants : [ { role : "spoke_with", name : "The client" } ]
		};

		structAppend( input, arguments.change, true );

		return input;
	}

	private struct function record( required struct input ){
		var made = call( "/api/v1/communications", "POST", arguments.input, clerk.token );

		expect( made.status ).toBe( 201, serializeJSON( made.body ) );

		return made.body.data;
	}

	private struct function show( required numeric id, required string token ){
		var found = call( "/api/v1/communications/#arguments.id#", "GET", {}, arguments.token );

		expect( found.status ).toBe( 200, serializeJSON( found.body ) );

		return found.body.data;
	}

	private struct function fileNamed( required struct entry, required string name ){
		var wanted  = arguments.name;
		var matches = arguments.entry.files.filter( ( file ) => file.originalName == wanted );

		expect( matches.len() ).toBe( 1, "No file [#wanted#] in " & serializeJSON( arguments.entry.files ) );

		return matches[ 1 ];
	}

	private numeric function storedCount(){
		return queryExecute( "SELECT COUNT(*) AS n FROM stored_files WHERE firm_id = :id", { id : firm.getId() } ).n;
	}

	/** @return { id, token } of a new user with this role ("" for none) */
	private struct function person( required any firm, required string name, required string role ){
		var made = users.createUser( arguments.firm.getId(), arguments.name, "#lCase( arguments.name )#@#arguments.firm.getSlug()#.test", "demo-password-123" );

		if ( len( arguments.role ) ) {
			users.assignRole( made.getId(), roles.getRoleBySlugForFirm( arguments.role, arguments.firm.getId() ).getId() );
		}

		return {
			"id"    : made.getId(),
			"token" : tokens.issue( firmId = arguments.firm.getId(), userId = made.getId(), name = arguments.name ).getPlainToken()
		};
	}

	private string function textFile( required string name, required string content ){
		var path = work & arguments.name;

		fileWrite( path, arguments.content );

		return path;
	}

	/** A multipart POST over real HTTP. An empty path sends no file. */
	private struct function upload(
		required string uri,
		required string token,
		required string path,
		required struct fields,
		string host = "#PREFIX#one.test"
	){
		var response = {};

		cfhttp( url = "http://127.0.0.1:" & cgi.server_port & arguments.uri, method = "post", result = "response", timeout = 60, multipart = true ) {
			cfhttpparam( type = "header", name = "Host", value = arguments.host );
			cfhttpparam( type = "header", name = "Authorization", value = "Bearer " & arguments.token );

			for ( var field in arguments.fields ) {
				cfhttpparam( type = "formfield", name = field, value = arguments.fields[ field ] );
			}

			if ( len( arguments.path ) ) {
				cfhttpparam( type = "file", name = "file", file = arguments.path );
			} else {
				cfhttpparam( type = "formfield", name = "nothing", value = "here" );
			}
		}

		var content = toString( response.fileContent ?: "" );

		return {
			"status" : val( response.statusCode ),
			"body"   : isJSON( content ) ? deserializeJSON( content ) : {}
		};
	}

	/** A download over real HTTP. */
	private struct function download( required numeric fileId, required string token, string host = "#PREFIX#one.test" ){
		var response = {};

		cfhttp( url = "http://127.0.0.1:" & cgi.server_port & "/api/v1/communication-files/#arguments.fileId#", method = "get", result = "response", timeout = 60, getAsBinary = "yes" ) {
			cfhttpparam( type = "header", name = "Host", value = arguments.host );

			if ( len( arguments.token ) ) {
				cfhttpparam( type = "header", name = "Authorization", value = "Bearer " & arguments.token );
			}
		}

		var headers = response.responseHeader ?: {};

		return {
			"status"      : val( response.statusCode ),
			"bytes"       : isBinary( response.fileContent ) ? response.fileContent : charsetDecode( toString( response.fileContent ), "utf-8" ),
			"disposition" : structKeyExists( headers, "Content-Disposition" ) ? toString( headers[ "Content-Disposition" ] ) : ""
		};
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
		var res = call( "/api/v1/matters", "POST", { enquiryId : acceptedEnquiry( arguments.clientName ).id, title : arguments.title }, owner.token );

		expect( res.status ).toBe( 201, serializeJSON( res.body ) );

		return res.body.data;
	}

	private struct function call(
		required string uri,
		string method = "GET",
		struct params = {},
		string token  = "",
		string host   = "#PREFIX#one.test"
	){
		setup();

		var headers = { "Host" : arguments.host };

		if ( len( arguments.token ) ) {
			headers[ "Authorization" ] = "Bearer " & arguments.token;
		}

		var event = this.request( route = arguments.uri, params = arguments.params, headers = headers, method = arguments.method );
		var body  = event.getRenderedContent();

		return {
			"status" : event.getStatusCode(),
			"body"   : isJSON( body ) ? deserializeJSON( body ) : {}
		};
	}

	/** Matters go first, then the firms: see "MySQL limits how many tables one cascade may touch" in AGENTS.md. */
	private function cleanup(){
		var firmIds = "SELECT id FROM firms WHERE slug LIKE :p";

		for ( var table in [ "communications", "documents", "stored_files", "matters" ] ) {
			queryExecute( "DELETE FROM #table# WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		}

		queryExecute( "DELETE FROM firms WHERE slug LIKE :p", { p : PREFIX & "%" } );
	}

}
