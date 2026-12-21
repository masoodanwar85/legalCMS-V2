/**
 * Documents and document automation (plan modules B08 and B09): uploads
 * are checked and kept privately, a version is never changed, approval is
 * of one exact version by someone else, a restore is a new version, a
 * download is refused to anyone who may not see the matter, and a
 * generation can be run again to give the same .docx.
 *
 * Uploads and downloads go over real HTTP to the running server (multipart
 * cannot be mocked), with the `Host` header choosing the firm. Everything
 * else goes through the mocked request.
 *
 * Fixtures are invented names and `example.test` addresses.
 *
 * Requires migrations to have run: `box migrate up`. Generation needs
 * ColdFusion's `document` package for the PDF (`cfpm install document`).
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-documents-";

	function beforeAll(){
		super.beforeAll();
		variables.tokens          = getInstance( "ApiTokenService@core" );
		variables.firms           = getInstance( "FirmService@core" );
		variables.users           = getInstance( "UserService@core" );
		variables.roles           = getInstance( "RoleService@core" );
		variables.intakeService   = getInstance( "IntakeService@clients" );
		variables.conflictService = getInstance( "ConflictService@clients" );
		variables.docx            = getInstance( "DocxWriter@documents" );
		cleanup();

		variables.firm  = firms.createFirm( name = "Documents One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Documents Two", slug = PREFIX & "two" );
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

		variables.work = getTempDirectory() & "zzt-documents-" & createUUID() & "/";
		directoryCreate( work );

		variables.documentService = getInstance( "DocumentService@documents" );
		variables.scanner         = prepareMock( getInstance( "FileScanner@documents" ) );
		variables.scanSettings    = getInstance( "coldbox:moduleSettings:documents" );
		variables.savedScan       = { scanCommand : scanSettings.scanCommand, allowUnscanned : scanSettings.allowUnscanned };
		variables.fakes           = expandPath( "/tests/resources/scanner" );
	}

	function afterAll(){
		scanSettings.scanCommand    = savedScan.scanCommand;
		scanSettings.allowUnscanned = savedScan.allowUnscanned;
		forgetScannerHealth();
		cleanup();

		if ( directoryExists( work ) ) {
			directoryDelete( work, true );
		}

		super.afterAll();
	}

	function run(){
		describe( "Documents", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			describe( "uploads and versions", function(){

				it( "keeps each upload as a new version and never changes an earlier one", function(){
					var matter = openMatter( "Una Upload", "Upload test" );
					var first  = pdfFile( "letter.pdf", "first" );
					var made   = upload( "/api/v1/documents", clerkToken, first, { matterId : matter.id, title : "Letter of demand", kind : "correspondence" } );

					expect( made.status ).toBe( 201, serializeJSON( made.body ) );
					expect( made.body.data.title ).toBe( "Letter of demand" );
					expect( made.body.data.kind ).toBe( "correspondence" );
					expect( made.body.data.versions.len() ).toBe( 1 );

					var v1 = made.body.data.versions[ 1 ];

					expect( v1.versionNumber ).toBe( 1 );
					expect( v1.source ).toBe( "upload" );
					expect( v1.files[ 1 ].originalName ).toBe( "letter.pdf" );
					expect( v1.files[ 1 ].mimeType ).toBe( "application/pdf" );
					expect( v1.sha256 ).toBe( lCase( hash( fileReadBinary( first ), "SHA-256" ) ) );

					var second = upload( "/api/v1/documents/#made.body.data.id#/upload", clerkToken, wordFile( "letter-v2.docx", "Second draft" ), { note : "Tracked changes accepted" } );

					expect( second.status ).toBe( 201, serializeJSON( second.body ) );
					expect( second.body.data.versions.len() ).toBe( 2 );
					expect( second.body.data.versions[ 1 ].versionNumber ).toBe( 2 );
					expect( second.body.data.versions[ 1 ].note ).toBe( "Tracked changes accepted" );
					// Version 1 is as it was.
					expect( second.body.data.versions[ 2 ].sha256 ).toBe( v1.sha256 );

					var got = download( v1.files[ 1 ].id, clerkToken );

					expect( got.status ).toBe( 200 );
					expect( lCase( hash( got.bytes, "SHA-256" ) ) ).toBe( v1.sha256 );
					expect( got.disposition ).toInclude( "attachment" );

					var listed = call( "/api/v1/documents", "GET", { matterId : matter.id }, clerkToken );

					expect( listed.status ).toBe( 200 );
					expect( listed.body.data.len() ).toBe( 1 );
					expect( listed.body.data[ 1 ].latestVersion.versionNumber ).toBe( 2 );

					// Only the details change; there is no way to edit a version.
					var changed = call( "/api/v1/documents/#made.body.data.id#", "PATCH", { category : "Demands", version : second.body.data.version }, clerkToken );

					expect( changed.status ).toBe( 200, serializeJSON( changed.body ) );
					expect( changed.body.data.category ).toBe( "Demands" );
					expect( changed.body.data.versions.len() ).toBe( 2 );
				} );

				it( "refuses a file that is not what it is named, an unknown type, macros, and no file", function(){
					var matter = openMatter( "Rita Refuse", "Refusal test" );
					var input  = { matterId : matter.id, title : "Should not be kept" };

					var disguised = upload( "/api/v1/documents", clerkToken, textFile( "scan.pdf", "not a pdf at all" ), input );

					expect( disguised.status ).toBe( 422 );
					expect( disguised.body.error.fieldErrors ).toHaveKey( "file" );

					expect( upload( "/api/v1/documents", clerkToken, textFile( "run.exe", "MZ" ), input ).status ).toBe( 422 );
					expect( upload( "/api/v1/documents", clerkToken, macroFile( "macro.docx" ), input ).status ).toBe( 422 );
					expect( upload( "/api/v1/documents", clerkToken, "", input ).status ).toBe( 422 );

					var listed = call( "/api/v1/documents", "GET", { matterId : matter.id }, clerkToken );

					expect( listed.body.data.len() ).toBe( 0 );
				} );

			} );

			describe( "signed engagement letters", function(){

				it( "attaches one exact version to a client's acceptance, and keeps it while on a legal hold", function(){
					var matter     = openMatter( "Enid Engaged", "Engagement letter test" );
					var elsewhere  = openMatter( "Edna Elsewhere", "Another matter" );
					var engagement = call( "/api/v1/engagements", "POST", { matterIds : [ matter.id ], title : "Will", scope : "A will" }, clerkToken ).body.data;

					engagement = call( "/api/v1/engagements/#engagement.id#/accept", "POST", { clientId : matter.clients[ 1 ].clientId, acceptedOn : "2026-01-05", acceptanceMethod : "signed", version : engagement.version }, clerkToken ).body.data;

					var acceptance = engagement.acceptances[ 1 ];
					var letter     = upload( "/api/v1/documents", clerkToken, pdfFile( "signed.pdf", "signed" ), { matterId : matter.id, title : "Signed letter", kind : "executed" } ).body.data;
					var wrong      = upload( "/api/v1/documents", clerkToken, pdfFile( "wrong.pdf", "wrong" ), { matterId : elsewhere.id, title : "Not theirs" } ).body.data;
					var uri        = "/api/v1/engagement-documents";
					var made       = call( uri, "POST", { acceptanceId : acceptance.id, documentId : letter.id }, clerkToken );

					expect( made.status ).toBe( 201, serializeJSON( made.body ) );
					expect( made.body.data.versionNumber ).toBe( 1 );
					expect( call( uri, "POST", { acceptanceId : acceptance.id, documentId : letter.id }, clerkToken ).status ).toBe( 409 );
					expect( call( uri, "POST", { acceptanceId : acceptance.id, documentId : wrong.id }, clerkToken ).body.error.fieldErrors ).toHaveKey( "documentId" );
					expect( call( uri, "POST", { acceptanceId : acceptance.id, documentId : letter.id, documentVersionId : wrong.versions[ 1 ].id }, clerkToken ).body.error.fieldErrors ).toHaveKey( "documentVersionId" );

					// A later version is not what was signed.
					upload( "/api/v1/documents/#letter.id#/upload", clerkToken, pdfFile( "later.pdf", "later" ), {} );

					var shown = call( uri, "GET", { matterId : matter.id }, clerkToken ).body.data;

					expect( shown.len() ).toBe( 1 );
					expect( shown[ 1 ].versionNumber ).toBe( 1 );
					expect( shown[ 1 ].acceptanceId ).toBe( acceptance.id );

					var one = uri & "/" & shown[ 1 ].id;

					expect( call( one, "DELETE", {}, otherOwnerToken, "#PREFIX#two.test" ).status ).toBe( 404 );
					expect( call( uri, "POST", { acceptanceId : acceptance.id, documentId : letter.id }, otherOwnerToken, "#PREFIX#two.test" ).status ).toBe( 422 );
					expect( call( uri, "GET", { matterId : matter.id }, nobodyToken ).status ).toBe( 403 );
					expect( call( uri, "GET", { matterId : matter.id }, otherOwnerToken, "#PREFIX#two.test" ).status ).toBe( 404 );

					var hold = call( "/api/v1/legal-holds", "POST", { matterId : matter.id, reason : "Claim expected" }, clerkToken ).body.data;

					expect( call( one, "DELETE", {}, clerkToken ).status ).toBe( 409 );
					expect( call( "/api/v1/legal-holds/#hold.id#/release", "POST", { reason : "Over", version : hold.version }, ownerToken ).status ).toBe( 200 );
					expect( call( one, "DELETE", {}, clerkToken ).status ).toBe( 204 );
					expect( call( uri, "GET", { matterId : matter.id }, clerkToken ).body.data ).toBeEmpty();
					expect( call( "/api/v1/documents/#letter.id#", "GET", {}, clerkToken ).status ).toBe( 200 );

					// Hidden with its matter.
					made = call( uri, "POST", { acceptanceId : acceptance.id, documentId : letter.id, documentVersionId : letter.versions[ 1 ].id }, clerkToken ).body.data;
					expect( call( "/api/v1/matter-access", "POST", { matterId : matter.id, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBeLT( 300 );
					expect( call( uri & "/" & made.id, "DELETE", {}, clerkToken ).status ).toBe( 404 );
					expect( call( uri, "GET", { matterId : matter.id }, clerkToken ).status ).toBe( 404 );
				} );

			} );

			describe( "approval and restore", function(){

				it( "approves one exact version, by someone other than its author, and not a later one", function(){
					var matter = openMatter( "Amy Approve", "Approval test" );
					var made   = upload( "/api/v1/documents", clerkToken, pdfFile( "advice.pdf", "advice one" ), { matterId : matter.id, title : "Advice" } ).body.data;
					var v1     = made.versions[ 1 ];

					// Staff cannot approve.
					expect( call( "/api/v1/documents/#made.id#/approve", "POST", { versionId : v1.id, sha256 : v1.sha256 }, clerkToken ).status ).toBe( 403 );

					// The hash of what the approver reviewed must be the version's.
					var wrong = call( "/api/v1/documents/#made.id#/approve", "POST", { versionId : v1.id, sha256 : repeatString( "0", 64 ) }, ownerToken );

					expect( wrong.status ).toBe( 422 );
					expect( wrong.body.error.fieldErrors ).toHaveKey( "sha256" );

					var approved = call( "/api/v1/documents/#made.id#/approve", "POST", { versionId : v1.id, sha256 : v1.sha256, note : "Fine to send" }, ownerToken );

					expect( approved.status ).toBe( 200, serializeJSON( approved.body ) );
					expect( approved.body.data.approvedVersion.versionNumber ).toBe( 1 );
					expect( approved.body.data.versions[ 1 ].approvedSha256 ).toBe( v1.sha256 );
					expect( approved.body.data.versions[ 1 ].approvedByName ).toBe( "Owner" );

					// Once only.
					expect( call( "/api/v1/documents/#made.id#/approve", "POST", { versionId : v1.id, sha256 : v1.sha256 }, ownerToken ).status ).toBe( 409 );

					// A later version is not covered by it.
					var later = upload( "/api/v1/documents/#made.id#/upload", clerkToken, pdfFile( "advice-2.pdf", "advice two" ), {} ).body.data;

					expect( later.versions[ 1 ].approvedAt ).toBe( "" );
					expect( later.approvedVersion.versionNumber ).toBe( 1 );

					// Nobody approves their own version.
					var own = upload( "/api/v1/documents/#made.id#/upload", ownerToken, pdfFile( "advice-3.pdf", "advice three" ), {} ).body.data;
					var mine = call( "/api/v1/documents/#made.id#/approve", "POST", { versionId : own.versions[ 1 ].id, sha256 : own.versions[ 1 ].sha256 }, ownerToken );

					expect( mine.status ).toBe( 422 );

					// Nor a version of another document.
					var otherDocument = upload( "/api/v1/documents", clerkToken, pdfFile( "other.pdf", "other" ), { matterId : matter.id, title : "Other" } ).body.data;

					expect( call( "/api/v1/documents/#made.id#/approve", "POST", { versionId : otherDocument.versions[ 1 ].id, sha256 : otherDocument.versions[ 1 ].sha256 }, ownerToken ).status ).toBe( 422 );
				} );

				it( "restores an earlier version as a new version with the same bytes", function(){
					var matter = openMatter( "Ray Restore", "Restore test" );
					var made   = upload( "/api/v1/documents", clerkToken, pdfFile( "will.pdf", "draft one" ), { matterId : matter.id, title : "Will" } ).body.data;
					var v1     = made.versions[ 1 ];

					upload( "/api/v1/documents/#made.id#/upload", clerkToken, pdfFile( "will-2.pdf", "draft two" ), {} );

					var restored = call( "/api/v1/documents/#made.id#/restore", "POST", { versionId : v1.id }, clerkToken );

					expect( restored.status ).toBe( 201, serializeJSON( restored.body ) );
					expect( restored.body.data.versions.len() ).toBe( 3 );

					var v3 = restored.body.data.versions[ 1 ];

					expect( v3.versionNumber ).toBe( 3 );
					expect( v3.source ).toBe( "restored" );
					expect( v3.restoredFromVersionId ).toBe( v1.id );
					expect( v3.sha256 ).toBe( v1.sha256 );
					expect( v3.approvedAt ).toBe( "" );
					expect( lCase( hash( download( v3.files[ 1 ].id, clerkToken ).bytes, "SHA-256" ) ) ).toBe( v1.sha256 );

					// The latest version cannot be restored onto itself.
					expect( call( "/api/v1/documents/#made.id#/restore", "POST", { versionId : v3.id }, clerkToken ).status ).toBe( 422 );
				} );

			} );

			describe( "who can see a document", function(){

				it( "denies an unauthorised download", function(){
					var matter = openMatter( "Dana Deny", "Download test" );
					var made   = upload( "/api/v1/documents", clerkToken, pdfFile( "private.pdf", "private" ), { matterId : matter.id, title : "Private" } ).body.data;
					var fileId = made.versions[ 1 ].files[ 1 ].id;

					// No token, and a user with no permission.
					expect( download( fileId, "" ).status ).toBe( 401 );
					expect( download( fileId, nobodyToken ).status ).toBe( 403 );

					// Another firm, on its own address: as if there were no such file.
					expect( download( fileId, otherOwnerToken, "#PREFIX#two.test" ).status ).toBe( 404 );
					// Another firm's token on this firm's address.
					expect( download( fileId, otherOwnerToken ).status ).toBe( 403 );

					// Behind a wall: the same "no such file".
					expect( call( "/api/v1/matter-access", "POST", { matterId : matter.id, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBe( 201 );
					expect( download( fileId, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/documents/#made.id#", "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/documents", "GET", { matterId : matter.id }, clerkToken ).status ).toBe( 404 );
					expect( upload( "/api/v1/documents/#made.id#/upload", clerkToken, pdfFile( "sneak.pdf", "sneak" ), {} ).status ).toBe( 404 );

					// The owner still can.
					expect( download( fileId, ownerToken ).status ).toBe( 200 );
				} );

				it( "keeps one firm's documents from another", function(){
					var matter = openMatter( "Cara Cross", "Cross-firm test" );
					var made   = upload( "/api/v1/documents", clerkToken, pdfFile( "ours.pdf", "ours" ), { matterId : matter.id, title : "Ours" } ).body.data;
					var there  = "#PREFIX#two.test";

					expect( call( "/api/v1/documents/#made.id#", "GET", {}, otherOwnerToken, there ).status ).toBe( 404 );
					expect( call( "/api/v1/documents/#made.id#", "PATCH", { title : "Theirs" }, otherOwnerToken, there ).status ).toBe( 404 );
					expect( call( "/api/v1/documents", "GET", { matterId : matter.id }, otherOwnerToken, there ).status ).toBe( 404 );
					expect( call( "/api/v1/documents/#made.id#/restore", "POST", { versionId : made.versions[ 1 ].id }, otherOwnerToken, there ).status ).toBe( 404 );
					expect( call( "/api/v1/documents/#made.id#/approve", "POST", { versionId : made.versions[ 1 ].id, sha256 : made.versions[ 1 ].sha256 }, otherOwnerToken, there ).status ).toBe( 404 );
					expect( upload( "/api/v1/documents", otherOwnerToken, pdfFile( "theirs.pdf", "theirs" ), { matterId : matter.id, title : "Theirs" }, there ).status ).toBe( 404 );
					expect( upload( "/api/v1/documents/#made.id#/upload", otherOwnerToken, pdfFile( "theirs.pdf", "theirs" ), {}, there ).status ).toBe( 404 );

					expect( call( "/api/v1/documents/#made.id#", "GET", {}, ownerToken ).body.data.title ).toBe( "Ours" );
				} );

				it( "keeps walled documents and other firms' ids out of every change", function(){
					var matter  = openMatter( "Wally Wall", "Wall test" );
					var made    = upload( "/api/v1/documents", clerkToken, pdfFile( "walled.pdf", "walled" ), { matterId : matter.id, title : "Walled" } ).body.data;
					var second  = openMatter( "Sam Second", "Second matter" );
					var elsewhere = upload( "/api/v1/documents", clerkToken, pdfFile( "elsewhere.pdf", "elsewhere" ), { matterId : second.id, title : "Elsewhere" } ).body.data;

					// A related document must be on the same matter.
					expect( call( "/api/v1/documents/#made.id#", "PATCH", { relatedDocumentId : elsewhere.id }, clerkToken ).status ).toBe( 422 );

					// Firm B's own document, given firm A's version id.
					var there  = "#PREFIX#two.test";
					var theirs = theirMatterDocument();

					expect( call( "/api/v1/documents/#theirs.id#/restore", "POST", { versionId : made.versions[ 1 ].id }, otherOwnerToken, there ).status ).toBe( 422 );
					expect( call( "/api/v1/documents/#theirs.id#/approve", "POST", { versionId : made.versions[ 1 ].id, sha256 : made.versions[ 1 ].sha256 }, otherOwnerToken, there ).status ).toBe( 422 );
					expect( call( "/api/v1/documents/#theirs.id#", "PATCH", { relatedDocumentId : made.id }, otherOwnerToken, there ).status ).toBe( 422 );

					expect( call( "/api/v1/matter-access", "POST", { matterId : matter.id, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBe( 201 );
					expect( call( "/api/v1/documents/#made.id#", "PATCH", { title : "Seen" }, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/documents/#made.id#/restore", "POST", { versionId : made.versions[ 1 ].id }, clerkToken ).status ).toBe( 404 );
				} );

				it( "does not let a restore turn someone's own bytes into someone else's to approve", function(){
					var matter = openMatter( "Rex Restore", "Self-approval test" );
					// The owner makes version 1; the clerk adds 2 and restores 1 as 3.
					var made = upload( "/api/v1/documents", ownerToken, pdfFile( "mine.pdf", "mine" ), { matterId : matter.id, title : "Mine" } ).body.data;

					upload( "/api/v1/documents/#made.id#/upload", clerkToken, pdfFile( "clerk.pdf", "clerk" ), {} );

					var restored = call( "/api/v1/documents/#made.id#/restore", "POST", { versionId : made.versions[ 1 ].id }, clerkToken ).body.data;
					var v3       = restored.versions[ 1 ];

					expect( v3.createdByName ).toBe( "Clerk" );
					expect( call( "/api/v1/documents/#made.id#/approve", "POST", { versionId : v3.id, sha256 : v3.sha256 }, ownerToken ).status ).toBe( 422 );
				} );

			} );

			describe( "templates and generation", function(){

				it( "checks a template's fields and clauses before it can be approved", function(){
					var bad = call( "/api/v1/document-templates", "POST", { name : "Bad fields", body : "Dear {{client.secret}}" }, ownerToken );

					expect( bad.status ).toBe( 422 );
					expect( bad.body.error.fieldErrors ).toHaveKey( "body" );
					expect( call( "/api/v1/document-templates", "POST", { name : "Unclosed", body : "{{##if clients.many}}open" }, ownerToken ).status ).toBe( 422 );
					expect( call( "/api/v1/document-templates", "POST", { name : "Staff", body : "Hello" }, clerkToken ).status ).toBe( 403 );

					var template = call( "/api/v1/document-templates", "POST", { name : "Needs clause", body : "{{clause:zzt-missing}}" }, ownerToken );

					expect( template.status ).toBe( 201, serializeJSON( template.body ) );

					var draft = template.body.data.versions[ 1 ];
					var refused = call( "/api/v1/document-templates/#template.body.data.id#/approve", "POST", { versionId : draft.id }, ownerToken );

					expect( refused.status ).toBe( 422 );
					expect( refused.body.error.message ).toInclude( "zzt-missing" );
				} );

				it( "generates a .docx and a PDF from approved text, and regenerates the same .docx", function(){
					var matter = openMatter( "Wendy Will", "Will of Wendy Will" );

					var clause = call( "/api/v1/clauses", "POST", { clauseKey : "revocation", name : "Revocation", body : "I revoke all earlier wills made by me." }, ownerToken );

					expect( clause.status ).toBe( 201, serializeJSON( clause.body ) );
					expect( call( "/api/v1/clauses/#clause.body.data.id#/approve", "POST", { versionId : clause.body.data.versions[ 1 ].id }, ownerToken ).status ).toBe( 200 );

					var body = "## Will of {{client.name}}"
						& chr( 10 ) & "Matter {{matter.number}}: {{matter.title}}"
						& chr( 10 ) & "{{clause:revocation}}"
						& chr( 10 ) & "{{##if clients.many}}"
						& chr( 10 ) & "We are several."
						& chr( 10 ) & "{{##else}}"
						& chr( 10 ) & "I am the only client."
						& chr( 10 ) & "{{/if}}"
						& chr( 10 ) & "{{##each clients}}"
						& chr( 10 ) & "Client: {{item.name}}"
						& chr( 10 ) & "{{/each}}"
						& chr( 10 ) & "Executor: {{input.executorName}}, reference {{input.reference}}"
						& chr( 10 ) & "Prepared by {{user.name}} for {{firm.name}}.";

					var template = call( "/api/v1/document-templates", "POST", { name : "Simple will", category : "Wills", body : body }, ownerToken ).body.data;

					// Not approved yet: nothing to generate from.
					expect( call( "/api/v1/document-templates/#template.id#/generate", "POST", { matterId : matter.id }, clerkToken ).status ).toBe( 422 );

					expect( call( "/api/v1/document-templates/#template.id#/approve", "POST", { versionId : template.versions[ 1 ].id }, ownerToken ).status ).toBe( 200 );

					var made = call(
						"/api/v1/document-templates/#template.id#/generate",
						"POST",
						{ matterId : matter.id, inputs : { executorName : "Pat Example", reference : "0012" } },
						clerkToken
					);

					expect( made.status ).toBe( 201, serializeJSON( made.body ) );
					expect( made.body.data.document.title ).toBe( "Simple will" );
					expect( made.body.data.document.versions[ 1 ].source ).toBe( "generated" );

					var files = made.body.data.document.versions[ 1 ].files;
					var word  = files.filter( ( f ) => f.role == "original" )[ 1 ];
					var pdf   = files.filter( ( f ) => f.role == "pdf" )[ 1 ];

					expect( word.extension ).toBe( "docx" );
					expect( pdf.extension ).toBe( "pdf" );

					var text = documentText( download( word.id, clerkToken ).bytes );

					expect( text ).toInclude( "Will of Wendy Will" );
					expect( text ).toInclude( "I revoke all earlier wills made by me." );
					expect( text ).toInclude( "I am the only client." );
					expect( text ).notToInclude( "We are several." );
					expect( text ).toInclude( "Client: Wendy Will" );
					expect( text ).toInclude( "Executor: Pat Example, reference 0012" );
					expect( text ).toInclude( "Prepared by Clerk for Documents One." );

					var pdfBytes = download( pdf.id, clerkToken ).bytes;

					expect( left( charsetEncode( pdfBytes, "iso-8859-1" ), 4 ) ).toBe( "%PDF" );

					// A new approved text since does not change what the run used.
					var redraft = call( "/api/v1/document-templates/#template.id#/draft", "POST", { body : "Something else entirely" }, ownerToken ).body.data;

					expect( call( "/api/v1/document-templates/#template.id#/approve", "POST", { versionId : redraft.versions[ 1 ].id }, ownerToken ).status ).toBe( 200 );

					var again = call( "/api/v1/generation-runs/#made.body.data.run.id#/regenerate", "POST", {}, clerkToken );

					expect( again.status ).toBe( 201, serializeJSON( again.body ) );
					expect( again.body.data.reproduced ).toBeTrue();
					expect( again.body.data.run.outputSha256 ).toBe( made.body.data.run.outputSha256 );
					expect( again.body.data.run.repeatOfRunId ).toBe( made.body.data.run.id );
					expect( again.body.data.document.id ).toBe( made.body.data.document.id );
					expect( again.body.data.document.versions[ 1 ].versionNumber ).toBe( 2 );

					var run = call( "/api/v1/generation-runs/#made.body.data.run.id#", "GET", {}, clerkToken );

					expect( run.status ).toBe( 200 );
					expect( run.body.data.snapshot.values[ "input.reference" ] ).toBe( "0012" );

					// Another firm sees no run, and cannot generate on this matter.
					expect( call( "/api/v1/generation-runs/#made.body.data.run.id#", "GET", {}, otherOwnerToken, "#PREFIX#two.test" ).status ).toBe( 404 );
					expect( call( "/api/v1/document-templates/#template.id#/generate", "POST", { matterId : matter.id }, otherOwnerToken, "#PREFIX#two.test" ).status ).toBe( 404 );

					// Behind a wall, neither the run nor a new generation.
					expect( call( "/api/v1/matter-access", "POST", { matterId : matter.id, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBe( 201 );
					expect( call( "/api/v1/generation-runs/#made.body.data.run.id#", "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/generation-runs/#made.body.data.run.id#/regenerate", "POST", {}, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/document-templates/#template.id#/generate", "POST", { matterId : matter.id }, clerkToken ).status ).toBe( 404 );
				} );

				it( "keeps one firm's templates, clauses and runs from another", function(){
					var there    = "#PREFIX#two.test";
					var clause   = call( "/api/v1/clauses", "POST", { clauseKey : "zzt-ours", name : "Ours", body : "Our wording." }, ownerToken ).body.data;
					var template = call( "/api/v1/document-templates", "POST", { name : "Ours only", body : "Hello {{client.name}}" }, ownerToken ).body.data;

					expect( call( "/api/v1/document-templates/#template.id#/approve", "POST", { versionId : template.versions[ 1 ].id }, ownerToken ).status ).toBe( 200 );

					for ( var path in [ "/api/v1/document-templates/#template.id#", "/api/v1/clauses/#clause.id#" ] ) {
						expect( call( path, "GET", {}, otherOwnerToken, there ).status ).toBe( 404 );
						expect( call( path, "PATCH", { name : "Theirs" }, otherOwnerToken, there ).status ).toBe( 404 );
						expect( call( path & "/draft", "POST", { body : "Theirs" }, otherOwnerToken, there ).status ).toBe( 404 );
						expect( call( path & "/approve", "POST", { versionId : 1 }, otherOwnerToken, there ).status ).toBe( 404 );
					}

					var theirTemplates = call( "/api/v1/document-templates", "GET", {}, otherOwnerToken, there ).body.data;
					var theirClauses   = call( "/api/v1/clauses", "GET", {}, otherOwnerToken, there ).body.data;

					expect( theirTemplates.filter( ( t ) => t.id == template.id ).len() ).toBe( 0 );
					expect( theirClauses.filter( ( c ) => c.id == clause.id ).len() ).toBe( 0 );

					// Their own approved template, aimed at our matter or our document.
					var matter = openMatter( "Gina Generate", "Generation isolation" );
					var ours   = upload( "/api/v1/documents", clerkToken, pdfFile( "ours-g.pdf", "ours" ), { matterId : matter.id, title : "Ours" } ).body.data;
					var mine   = call( "/api/v1/document-templates", "POST", { name : "Theirs", body : "Hello" }, otherOwnerToken, there ).body.data;

					expect( call( "/api/v1/document-templates/#mine.id#/approve", "POST", { versionId : mine.versions[ 1 ].id }, otherOwnerToken, there ).status ).toBe( 200 );
					expect( call( "/api/v1/document-templates/#mine.id#/generate", "POST", { matterId : matter.id }, otherOwnerToken, there ).status ).toBe( 404 );

					var theirMatter = theirMatterDocument().matterId;

					expect( call( "/api/v1/document-templates/#mine.id#/generate", "POST", { matterId : theirMatter, documentId : ours.id }, otherOwnerToken, there ).status ).toBe( 404 );

					// A run of ours, regenerated from there.
					var run = call( "/api/v1/document-templates/#template.id#/generate", "POST", { matterId : matter.id }, clerkToken );

					expect( run.status ).toBe( 201, serializeJSON( run.body ) );
					expect( call( "/api/v1/generation-runs/#run.body.data.run.id#/regenerate", "POST", {}, otherOwnerToken, there ).status ).toBe( 404 );
				} );

			} );


			describe( "scanning a file again", function(){

				beforeEach( function( currentSpec ){
					// As production: a file that has not passed is never served.
					scanSettings.allowUnscanned = false;
					scanSettings.scanCommand    = fakes & "/clean.sh";
					forgetScannerHealth();
				} );

				it( "scans a waiting file again, and serves it once it passes", function(){
					var fileId = waitingFile( "Rhea Rescan", "rescan.pdf", "failed" );

					expect( () => documentService.openFile( firm.getId(), ownerUser, fileId ) ).toThrow( "Documents.UnusableFile" );

					var result = call( "/api/v1/document-files/#fileId#/rescan", "POST", {}, clerkToken );

					expect( result.status ).toBe( 200, serializeJSON( result.body ) );
					expect( result.body.data.scanStatus ).toBe( "clean" );
					expect( result.body.data.scannedAt ).notToBeEmpty();
					expect( documentService.openFile( firm.getId(), ownerUser, fileId ).path ).notToBeEmpty();

					// The earlier result is kept in the change log.
					var logged = queryExecute(
						"SELECT before_json FROM api_change_log WHERE firm_id = :f AND resource_type = 'stored_file' AND resource_id = :id",
						{ f : firm.getId(), id : storedIdOf( fileId ) }
					);

					expect( logged.recordCount ).toBe( 1 );
					expect( logged.before_json ).toInclude( "failed" );
				} );

				it( "leaves a file the scanner still cannot pass undownloadable", function(){
					var fileId = waitingFile( "Stella Still", "still.pdf", "not_scanned" );

					scanSettings.scanCommand = fakes & "/no-such-scanner";

					var result = call( "/api/v1/document-files/#fileId#/rescan", "POST", {}, clerkToken );

					expect( result.status ).toBe( 200, serializeJSON( result.body ) );
					expect( result.body.data.scanStatus ).toBe( "failed" );
					expect( () => documentService.openFile( firm.getId(), ownerUser, fileId ) ).toThrow( "Documents.UnusableFile" );
				} );

				it( "never scans an infected or a clean file again", function(){
					var infected = waitingFile( "Ivy Infected", "infected.pdf", "infected" );
					var refused  = call( "/api/v1/document-files/#infected#/rescan", "POST", {}, ownerToken );

					expect( refused.status ).toBe( 422 );
					expect( scanStatusOf( infected ) ).toBe( "infected" );

					var clean = waitingFile( "Cleo Clean", "clean.pdf", "clean" );

					expect( call( "/api/v1/document-files/#clean#/rescan", "POST", {}, ownerToken ).status ).toBe( 422 );
				} );

				it( "records a file missing from storage as failed, never clean", function(){
					var fileId = waitingFile( "Mona Missing", "missing.pdf", "failed" );
					var key    = queryExecute( "SELECT storage_key FROM stored_files WHERE id = :id", { id : storedIdOf( fileId ) } ).storage_key;
					var path   = getInstance( "FileStore@documents" ).pathOf( firm.getId(), key );

					fileDelete( path );

					var result = call( "/api/v1/document-files/#fileId#/rescan", "POST", {}, clerkToken );

					expect( result.status ).toBe( 200, serializeJSON( result.body ) );
					expect( result.body.data.scanStatus ).toBe( "failed" );
					expect( result.body.data.scanDetail ).toInclude( "missing" );
				} );

				it( "refuses when no scanner is set up", function(){
					var fileId = waitingFile( "Nell Noscan", "noscan.pdf", "not_scanned" );

					scanSettings.scanCommand = "";

					var result = call( "/api/v1/document-files/#fileId#/rescan", "POST", {}, clerkToken );

					expect( result.status ).toBe( 422 );
					expect( result.body.error.message ).toInclude( "No malware scanner" );
					expect( scanStatusOf( fileId ) ).toBe( "not_scanned" );
				} );

				it( "needs documents.manage, and keeps walls and other firms out", function(){
					var fileId = waitingFile( "Wally Wall", "walled.pdf", "failed" );

					expect( call( "/api/v1/document-files/#fileId#/rescan", "POST", {}, nobodyToken ).status ).toBe( 403 );
					expect( call( "/api/v1/document-files/#fileId#/rescan", "POST", {}, otherOwnerToken, "#PREFIX#two.test" ).status ).toBe( 404 );

					var matterId = queryExecute(
						"SELECT d.matter_id FROM documents d JOIN document_versions v ON v.document_id = d.id JOIN document_version_files f ON f.document_version_id = v.id WHERE f.id = :id",
						{ id : fileId }
					).matter_id;

					expect( call( "/api/v1/matter-access", "POST", { matterId : matterId, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBe( 201 );
					expect( call( "/api/v1/document-files/#fileId#/rescan", "POST", {}, clerkToken ).status ).toBe( 404 );
					expect( scanStatusOf( fileId ) ).toBe( "failed" );
				} );

				it( "scans every waiting file of the firm, and only that firm's", function(){
					var ours   = [ waitingFile( "Bea Bulk", "bulk-1.pdf", "failed" ), waitingFile( "Bo Bulk", "bulk-2.pdf", "not_scanned" ) ];
					var infected = waitingFile( "Ina Bulk", "bulk-3.pdf", "infected" );
					var theirs = theirMatterDocument().versions[ 1 ].files[ 1 ].id;

					queryExecute(
						"UPDATE stored_files SET scan_status = 'failed' WHERE id = :id",
						{ id : storedIdOf( theirs ) }
					);

					expect( call( "/api/v1/file-scans", "GET", {}, clerkToken ).status ).toBe( 403 );
					expect( call( "/api/v1/file-scans/rescan", "POST", {}, clerkToken ).status ).toBe( 403 );
					expect( call( "/api/v1/file-scans", "GET", {}, ownerToken ).body.data.waiting ).toBeGTE( 2 );

					var afterId = 0;
					var clean   = 0;
					var failed  = 0;
					var done    = false;
					var rounds  = 0;

					while ( !done && rounds < 50 ) {
						var batch = call( "/api/v1/file-scans/rescan", "POST", { afterId : afterId }, ownerToken );

						expect( batch.status ).toBe( 200, serializeJSON( batch.body ) );
						afterId = batch.body.data.nextAfterId;
						clean  += batch.body.data.clean;
						failed += batch.body.data.failed;
						done    = batch.body.data.done;
						rounds++;
					}

					expect( done ).toBeTrue();
					expect( clean ).toBeGTE( 2 );

					for ( var fileId in ours ) {
						expect( scanStatusOf( fileId ) ).toBe( "clean" );
					}

					expect( scanStatusOf( infected ) ).toBe( "infected" );
					expect( scanStatusOf( theirs ) ).toBe( "failed" );
					// Only what the scanner still could not pass is left waiting.
					expect( call( "/api/v1/file-scans", "GET", {}, ownerToken ).body.data.waiting ).toBe( failed );
					expect( call( "/api/v1/file-scans", "GET", {}, otherOwnerToken, "#PREFIX#two.test" ).body.data.waiting ).toBeGTE( 1 );
				} );

				it( "refuses to scan everything while the scanner is not answering", function(){
					var fileId = waitingFile( "Nia Nope", "nope.pdf", "failed" );

					scanSettings.scanCommand = fakes & "/no-such-scanner";
					forgetScannerHealth();

					var result = call( "/api/v1/file-scans/rescan", "POST", {}, ownerToken );

					expect( result.status ).toBe( 422 );
					expect( result.body.error.message ).toInclude( "not answering" );
					expect( scanStatusOf( fileId ) ).toBe( "failed" );
				} );

			} );
		} );
	}

	/* ------------------------------------------------------------ helpers */

	private string function pdfFile( required string name, required string marker ){
		var path = work & arguments.name;

		fileWrite( path, "%PDF-1.4" & chr( 10 ) & "% #arguments.marker# #createUUID()#" & chr( 10 ) & "%%EOF" & chr( 10 ) );

		return path;
	}

	private string function textFile( required string name, required string content ){
		var path = work & arguments.name;

		fileWrite( path, arguments.content );

		return path;
	}

	private string function wordFile( required string name, required string text ){
		var path = work & arguments.name;

		fileWrite( path, docx.write( [ { style : "normal", text : arguments.text } ] ) );

		return path;
	}

	/** A real .docx with a macro project inside. */
	private string function macroFile( required string name ){
		var path   = work & arguments.name;
		var buffer = createObject( "java", "java.io.ByteArrayOutputStream" ).init();
		var zip    = createObject( "java", "java.util.zip.ZipOutputStream" ).init( buffer );

		for ( var entry in [ "[Content_Types].xml", "word/document.xml", "word/vbaProject.bin" ] ) {
			zip.putNextEntry( createObject( "java", "java.util.zip.ZipEntry" ).init( entry ) );
			zip.write( charsetDecode( "<x/>", "utf-8" ) );
			zip.closeEntry();
		}

		zip.close();
		fileWrite( path, buffer.toByteArray() );

		return path;
	}

	/** The text of a .docx's document.xml. */
	private string function documentText( required binary bytes ){
		var zip   = createObject( "java", "java.util.zip.ZipInputStream" ).init( createObject( "java", "java.io.ByteArrayInputStream" ).init( arguments.bytes ) );
		var entry = zip.getNextEntry();

		while ( !isNull( entry ) ) {
			if ( entry.getName() == "word/document.xml" ) {
				var scanner = createObject( "java", "java.util.Scanner" ).init( zip, "UTF-8" ).useDelimiter( "\A" );

				return reReplace( scanner.next(), "<[^>]+>", "", "all" );
			}

			entry = zip.getNextEntry();
		}

		return "";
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

		cfhttp( url = "http://127.0.0.1:" & cgi.server_port & "/api/v1/document-files/#arguments.fileId#", method = "get", result = "response", timeout = 60, getAsBinary = "yes" ) {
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

	/** A file uploaded to a new matter, then given this scan status, as if the scanner had been down. @return its version file id */
	private numeric function waitingFile( required string clientName, required string name, required string status ){
		var matter = openMatter( arguments.clientName, "Scan " & arguments.name );
		var made   = upload( "/api/v1/documents", clerkToken, pdfFile( arguments.name, arguments.name ), { matterId : matter.id, title : arguments.name } );

		expect( made.status ).toBe( 201, serializeJSON( made.body ) );

		var fileId = made.body.data.versions[ 1 ].files[ 1 ].id;

		queryExecute(
			"UPDATE stored_files SET scan_status = :s, scanned_at = NULL WHERE id = :id",
			{ s : arguments.status, id : storedIdOf( fileId ) }
		);

		return fileId;
	}

	private numeric function storedIdOf( required numeric fileId ){
		return queryExecute( "SELECT stored_file_id FROM document_version_files WHERE id = :id", { id : arguments.fileId } ).stored_file_id;
	}

	private string function scanStatusOf( required numeric fileId ){
		return queryExecute( "SELECT scan_status FROM stored_files WHERE id = :id", { id : storedIdOf( arguments.fileId ) } ).scan_status;
	}

	/** The scanner's health answer is kept a minute; make the next call ask again. */
	private function forgetScannerHealth(){
		scanner.$property( propertyName = "lastHealth", mock = { "at" : dateAdd( "n", -5, now() ), "status" : "" } );
	}

	/** A document on a matter of the other firm (made once). */
	private struct function theirMatterDocument(){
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

		var made = upload( "/api/v1/documents", otherOwnerToken, pdfFile( "theirs-own.pdf", "theirs" ), { matterId : matter.body.data.id, title : "Theirs" }, "#PREFIX#two.test" );

		expect( made.status ).toBe( 201, serializeJSON( made.body ) );
		variables.theirs = made.body.data;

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

	/**
	 * Documents and matters go first, then the firms: deleting a firm that
	 * still holds them in one statement can pass MySQL's limit on how many
	 * tables one cascade may touch. Stored bytes are left in storage/ (it is
	 * not served and is gitignored).
	 */
	private function cleanup(){
		var firmIds = "SELECT id FROM firms WHERE slug LIKE :p";

		queryExecute( "DELETE FROM generation_runs WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "DELETE FROM documents WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "DELETE FROM stored_files WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "DELETE FROM document_templates WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "DELETE FROM clauses WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "UPDATE matters SET parent_matter_id = NULL WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "DELETE FROM matters WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "DELETE FROM firms WHERE slug LIKE :p", { p : PREFIX & "%" } );
	}

}
