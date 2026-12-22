/**
 * Wills, safe custody, probate and estate administration (plan modules E01 to
 * E03): what approval checks, what a legal hold stops, a grant without a will
 * here, and an estate account that balances and never pays out more than the
 * approved plan and the money available allow.
 *
 * Names, amounts and dates are invented. Nothing here is a legal requirement.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-estates-";
	variables.THEIRS = "zzt-estates-two.test";

	function beforeAll(){
		super.beforeAll();
		variables.tokens          = getInstance( "ApiTokenService@core" );
		variables.firms           = getInstance( "FirmService@core" );
		variables.users           = getInstance( "UserService@core" );
		variables.roles           = getInstance( "RoleService@core" );
		variables.intakeService   = getInstance( "IntakeService@clients" );
		variables.conflictService = getInstance( "ConflictService@clients" );
		cleanup();

		variables.firm  = firms.createFirm( name = "Estates One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Estates Two", slug = PREFIX & "two" );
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

	}

	function afterAll(){
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "Wills and estates", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			describe( "wills", function(){

				it( "takes a will from draft to signed, with its text fixed once approved", function(){
					var matter = openMatter( "Wilma Example", "Will" );
					var will   = made( "wills", willFor( matter ) );
					var uri    = "/api/v1/wills/#will.id#";

					expect( will.testatorName ).toBe( "Wilma Example" );
					expect( will.issues ).toBeEmpty();
					expect( will.appointments[ 1 ].personName ).toBe( "Eddie Executor" );
					expect( will.gifts[ 1 ].amount ).toBe( "5000.00" );
					expect( will.residue.len() ).toBe( 3 );

					expect( call( uri & "/sign", "POST", { signedOn : "2026-02-01", version : will.version }, ownerToken ).status ).toBe( 422 );
					expect( call( uri & "/approve", "POST", { version : will.version }, clerkToken ).status ).toBe( 403 );

					var approved = sent( uri & "/approve", { version : will.version } );

					expect( approved.status ).toBe( "approved" );
					expect( approved.approvedByName ).toBe( "Owner" );

					var late = call( uri, "PATCH", { otherWishes : "Changed", gifts : [], version : approved.version }, ownerToken );

					expect( late.status ).toBe( 422 );
					expect( read( uri ).gifts.len() ).toBe( 1 );

					// Back to draft drops the approval.
					var draft = sent( uri & "/redraft", { version : approved.version } );

					expect( draft.status ).toBe( "draft" );
					expect( draft.approvedByName ).toBe( "" );
					expect( draft.approvedAt ).toBe( "" );

					var again  = sent( uri & "/approve", { version : draft.version } );
					var signed = sent( uri & "/sign", { signedOn : "2026-02-01", witnessNames : "Walt and Wendy", version : again.version } );

					expect( signed.status ).toBe( "signed" );
					expect( call( uri & "/redraft", "POST", { version : signed.version }, ownerToken ).status ).toBe( 422 );
					expect( call( uri & "/retire", "POST", { retiredOn : "2026-01-01", reason : "Too early", version : signed.version }, ownerToken ).status ).toBe( 422 );
					expect( sent( uri & "/retire", { retiredOn : "2026-03-01", reason : "Replaced", version : signed.version } ).status ).toBe( "retired" );
				} );

				it( "adds shares exactly, and does not approve a part, or a condition with no other outcome", function(){
					var matter = openMatter( "Rita Residue", "Will" );
					var will   = made( "wills", willFor( matter ) );
					var uri    = "/api/v1/wills/#will.id#";
					var third  = ( name ) => { return { recipientName : name, shareNumerator : 33, shareDenominator : 100 }; };
					var short  = changed( uri, { residue : [ third( "A" ), third( "B" ), third( "C" ) ], version : will.version } );

					expect( short.issues[ 1 ].key ).toBe( "residue_total" );
					// A blocking point is not talked away by a note.
					expect( call( uri & "/approve", "POST", { note : "Fine", version : short.version }, ownerToken ).status ).toBe( 422 );
					expect( read( uri ).status ).toBe( "draft" );

					var mixed = changed( uri, {
						residue : [
							{ recipientName : "A", shareNumerator : 1, shareDenominator : 2 },
							{ recipientName : "B", shareNumerator : 1, shareDenominator : 3 },
							{ recipientName : "C", shareNumerator : 1, shareDenominator : 6, conditionText : "If C survives me" }
						],
						version : short.version
					} );

					expect( mixed.issues.map( ( i ) => i.key ) ).toBe( [ "residue_condition" ] );
					expect( call( uri & "/approve", "POST", { note : "Fine", version : mixed.version }, ownerToken ).status ).toBe( 422 );
				} );

				it( "asks for a note when there is no executor, and refuses bad lines, strangers and stale edits", function(){
					var matter = openMatter( "Nora Note", "Will" );
					var other  = openMatter( "Someone Else", "Other" );
					var will   = made( "wills", { matterId : matter.id, clientId : matter.clients[ 1 ].clientId } );
					var uri    = "/api/v1/wills/#will.id#";

					expect( will.issues.map( ( i ) => i.key ) ).toBe( [ "no_residue", "no_executor" ] );
					expect( call( uri & "/approve", "POST", { version : will.version }, ownerToken ).body.error.fieldErrors ).toHaveKey( "note" );

					expect( call( "/api/v1/wills", "POST", { matterId : matter.id, clientId : other.clients[ 1 ].clientId }, ownerToken ).status ).toBe( 422 );
					expect( call( uri, "PATCH", { residue : [ { recipientName : "A", shareNumerator : 2, shareDenominator : 1 } ], version : will.version }, ownerToken ).body.error.fieldErrors ).toHaveKey( "residue" );
					expect( call( uri, "PATCH", { gifts : [ { kind : "money", description : "No amount", recipientName : "A" } ], version : will.version }, ownerToken ).status ).toBe( 422 );
					expect( call( uri, "PATCH", { gifts : "none", version : will.version }, ownerToken ).status ).toBe( 422 );
					expect( call( uri, "PATCH", { otherWishes : "X" }, ownerToken ).status ).toBe( 422 );
					expect( sent( uri & "/approve", { note : "Codicil to follow", version : will.version } ).status ).toBe( "approved" );
					expect( call( uri & "/redraft", "POST", { version : will.version }, ownerToken ).status ).toBe( 409 );
				} );

			} );

			describe( "a will's document", function(){

				it( "fills an approved template from the answers, and adds later changes as a new version", function(){
					var matter = openMatter( "Greta Generate", "Will" );
					var will   = made( "wills", willFor( matter ) );
					var uri    = "/api/v1/wills/#will.id#";
					var clause = made( "clauses", {
						clauseKey : "zzt-executors",
						name      : "Executors",
						body      : "I appoint {{will.executorNames}} as my executor{{##if will.manyExecutors}}s{{/if}}."
					} );
					sent( "/api/v1/clauses/#clause.id#/approve", { versionId : clause.versions[ 1 ].id } );

					will = changed( uri, {
						version      : will.version,
						appointments : [
							{ role : "executor", personName : "Ann Able" },
							{ role : "executor", personName : "Bo <Best> & Co" },
							{ role : "executor", personName : "Cy Clear" }
						],
						gifts : [
							{ kind : "money", description : "Cash", amount : "1234567.50", recipientName : "Example Charity", conditionText : "it still exists", ifFails : "it falls into the rest" },
							{ kind : "item", description : "My piano", recipientName : "Dee" }
						]
					} );

					var template = approvedTemplate( arrayToList( [
						"{{##if will.draft}}DRAFT ONLY{{/if}}",
						"This is the {{will.kind}} of {{will.name}}.",
						"{{clause:zzt-executors}}",
						"{{##if will.guardianNames}}Guardians: {{will.guardianNames}}{{##else}}No guardian.{{/if}}",
						"{{##each will.gifts}}",
						"({{item.position}}) {{item.description}}{{##if item.amount}} ${{item.amount}}{{/if}} to {{item.recipient}}{{##if item.condition}} if {{item.condition}}, otherwise {{item.ifFails}}{{/if}}.",
						"{{/each}}",
						"{{##each will.residue}}",
						"{{item.share}} to {{item.recipient}};",
						"{{/each}}",
						"Address: {{input.address}}"
					], chr( 10 ) ) );

					var listed = call( "/api/v1/document-templates", "GET", {}, clerkToken ).body.data.filter( ( t ) => t.id == template.id )[ 1 ];
					expect( listed.sources ).toBe( [ "will" ] );

					// Without a will there is nothing to fill it from.
					var bare = call( "/api/v1/document-templates/#template.id#/generate", "POST", { matterId : matter.id }, clerkToken );
					expect( bare.status ).toBe( 422 );
					expect( bare.body.error.fieldErrors ).toHaveKey( "templateId" );

					var input = { templateId : template.id, title : "Will of Greta", inputs : { address : "1 Example Street" }, version : will.version };
					var first = call( uri & "/generate", "POST", input, clerkToken );

					expect( first.status ).toBe( 201, serializeJSON( first.body ) );
					expect( first.body.data.document.matterId ).toBe( matter.id );
					expect( first.body.data.run.snapshot.sources.will.id ).toBe( will.id );

					var text = wordText( first.body.data.document );

					expect( text ).toInclude( "DRAFT ONLY" );
					expect( text ).toInclude( "This is the will of Greta Generate." );
					expect( text ).toInclude( "I appoint Ann Able, Bo &lt;Best&gt; &amp; Co and Cy Clear as my executors." );
					expect( text ).toInclude( "No guardian." );
					expect( text ).toInclude( "(1) Cash $1,234,567.50 to Example Charity if it still exists, otherwise it falls into the rest." );
					expect( text ).toInclude( "(2) My piano to Dee." );
					expect( text ).toInclude( "1/3 to A;" );
					expect( text ).toInclude( "Address: 1 Example Street" );

					// The will itself is untouched, and a stale screen generates nothing.
					expect( read( uri ).version ).toBe( will.version );
					var approved = sent( uri & "/approve", { version : will.version } );
					expect( call( uri & "/generate", "POST", input, clerkToken ).status ).toBe( 409 );

					var second = call( uri & "/generate", "POST", { templateId : template.id, documentId : first.body.data.document.id, version : approved.version }, clerkToken );
					expect( second.status ).toBe( 201, serializeJSON( second.body ) );
					expect( second.body.data.document.id ).toBe( first.body.data.document.id );
					expect( second.body.data.document.versions.len() ).toBe( 2 );
					expect( wordText( second.body.data.document ) ).notToInclude( "DRAFT ONLY" );

					// Run again, the first one still says what it said.
					var again = call( "/api/v1/generation-runs/#first.body.data.run.id#/regenerate", "POST", {}, clerkToken );
					expect( again.body.data.reproduced ).toBeTrue();

					// Never from a signed will.
					var signed = sent( uri & "/sign", { signedOn : "2026-02-01", version : approved.version } );
					expect( call( uri & "/generate", "POST", { templateId : template.id, version : signed.version }, clerkToken ).status ).toBe( 422 );
				} );

				it( "links the exact signed copy once the signing is recorded", function(){
					var matter   = openMatter( "Sid Signed", "Will" );
					var will     = made( "wills", willFor( matter ) );
					var uri      = "/api/v1/wills/#will.id#";
					var template = approvedTemplate( "Signed copy" );
					var copy     = call( "/api/v1/document-templates/#template.id#/generate", "POST", { matterId : matter.id }, ownerToken ).body.data.document;
					var elsewhere = call( "/api/v1/document-templates/#template.id#/generate", "POST", { matterId : openMatter( "Else Where", "Other" ).id }, ownerToken ).body.data.document;

					expect( call( uri & "/original", "POST", { documentId : copy.id, version : will.version }, ownerToken ).status ).toBe( 422 );

					var approved = sent( uri & "/approve", { version : will.version } );
					var signed   = sent( uri & "/sign", { signedOn : "2026-02-01", version : approved.version } );

					expect( call( uri & "/original", "POST", { documentId : elsewhere.id, version : signed.version }, ownerToken ).status ).toBe( 422 );
					expect( call( uri & "/original", "POST", { documentId : copy.id, version : signed.version }, nobodyToken ).status ).toBe( 403 );
					expect( call( uri & "/original", "POST", { documentId : copy.id, version : signed.version }, otherOwnerToken, THEIRS ).status ).toBe( 404 );

					var linked = sent( uri & "/original", { documentId : copy.id, version : signed.version } );

					expect( linked.signedDocument.documentId ).toBe( copy.id );
					expect( linked.signedDocument.versionNumber ).toBe( 1 );

					// A later version does not move it.
					call( "/api/v1/document-templates/#template.id#/generate", "POST", { matterId : matter.id, documentId : copy.id }, ownerToken );
					expect( read( uri ).signedDocument.versionNumber ).toBe( 1 );

					// Changing it waits for a legal hold to end.
					made( "legal-holds", { matterId : matter.id, reason : "Claim expected" } );
					expect( call( uri & "/original", "POST", { documentId : copy.id, version : linked.version }, ownerToken ).status ).toBe( 409 );
				} );

				it( "needs both permissions and sight of the matter, and stays in the firm and on the matter", function(){
					var matter   = openMatter( "Wanda Walled", "Will" );
					var will     = made( "wills", willFor( matter ) );
					var uri      = "/api/v1/wills/#will.id#/generate";
					var template = approvedTemplate( "Will of {{will.name}}" );
					var input    = { templateId : template.id, version : will.version };

					expect( call( uri, "POST", input, nobodyToken ).status ).toBe( 403 );

					// documents.manage without estates.view
					var role = roles.createRole( firm.getId(), "Filing", "filing" );
					roles.grantPermission( role.getId(), "documents.manage" );
					users.assignRole( nobody.getId(), role.getId() );
					expect( call( uri, "POST", input, nobodyToken ).status ).toBe( 403 );

					expect( call( uri, "POST", input, otherOwnerToken, THEIRS ).status ).toBe( 404 );
					expect( call( uri, "POST", { version : will.version }, clerkToken ).status ).toBe( 422 );
					expect( call( uri, "POST", { templateId : template.id }, clerkToken ).status ).toBe( 422 );

					// Another matter cannot be named: the document goes on the will's own.
					var elsewhere = openMatter( "Else Where", "Other" );
					var there     = call( "/api/v1/document-templates/#approvedTemplate( 'Hello' ).id#/generate", "POST", { matterId : elsewhere.id }, clerkToken ).body.data.document;
					expect( call( uri, "POST", { templateId : template.id, documentId : there.id, version : will.version }, clerkToken ).status ).toBe( 422 );
					expect( call( uri, "POST", { templateId : template.id, matterId : elsewhere.id, version : will.version }, clerkToken ).body.data.document.matterId ).toBe( matter.id );

					expect( call( "/api/v1/matter-access", "POST", { matterId : matter.id, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBe( 201 );
					expect( call( uri, "POST", input, clerkToken ).status ).toBe( 404 );
				} );

			} );

			describe( "safe custody", function(){

				it( "releases an original once, on an authority, and never during a legal hold", function(){
					var matter = openMatter( "Cass Custody", "Will" );
					var will   = made( "wills", willFor( matter ) );
					var record = made( "custody-records", custodyFor( matter, will.id ) );
					var uri    = "/api/v1/custody-records/#record.id#";

					expect( changed( uri, { location : "Safe 2", version : record.version } ).location ).toBe( "Safe 2" );
					expect( call( uri & "/release", "POST", { releasedOn : "2026-03-01", releasedTo : "Cass", version : 2 }, ownerToken ).status ).toBe( 422 );

					var hold    = made( "legal-holds", { matterId : matter.id, reason : "Claim expected" } );
					var release = { releasedOn : "2026-03-01", releasedTo : "Cass", releaseAuthority : "Signed request", version : 2 };

					expect( call( uri & "/release", "POST", release, ownerToken ).status ).toBe( 409 );
					expect( read( uri ).status ).toBe( "held" );
					sent( "/api/v1/legal-holds/#hold.id#/release", { reason : "Over", version : hold.version } );

					// People come for their will after the matter has closed.
					queryExecute( "UPDATE matters SET status = 'closed', closed_on = '2026-02-20' WHERE id = :id", { id : matter.id } );
					expect( sent( uri & "/release", release ).status ).toBe( "released" );
					expect( call( uri & "/release", "POST", { releasedOn : "2026-03-02", releasedTo : "X", releaseAuthority : "X", version : 3 }, ownerToken ).status ).toBe( 422 );
					expect( call( uri, "PATCH", { location : "Safe 3", version : 3 }, ownerToken ).status ).toBe( 422 );
					expect( call( "/api/v1/custody-records", "POST", custodyFor( matter, will.id ), ownerToken ).status ).toBe( 422 );
				} );

				it( "lists and searches the register", function(){
					var matter = openMatter( "Lena List", "Will" );
					var will   = made( "wills", willFor( matter ) );
					var record = made( "custody-records", custodyFor( matter, will.id ) );

					expect( listed( "custody-records", { q : "Lena", status : "held" } ) ).toBe( [ record.id ] );
					expect( listed( "custody-records", { q : "Lena", status : "released" } ) ).toBeEmpty();
					expect( listed( "wills", { q : "Lena" } ) ).toBe( [ will.id ] );
					expect( listed( "wills", { matterId : matter.id, status : "signed" } ) ).toBeEmpty();
					expect( call( "/api/v1/wills", "GET", { status : "nonsense" }, ownerToken ).status ).toBe( 422 );
				} );

			} );

			describe( "probate", function(){

				it( "needs no will here, and follows an application through a requisition to a grant", function(){
					var matter = openMatter( "Pia Probate", "Probate" );
					var estate = estateFor( matter );

					expect( estate.willId ).toBe( "" );

					var application = made( "probate-applications", { estateId : estate.id, grantKind : "probate", applicantNames : "Pia Probate", courtName : "Example Court", noticePublishedOn : "2026-01-20" } );
					var uri         = "/api/v1/probate-applications/#application.id#";
					var question    = { applicationId : application.id, raisedOn : "2026-02-10", respondBy : "2027-02-10", details : "Explain the staple marks" };

					expect( call( "/api/v1/probate-requisitions", "POST", question, ownerToken ).status ).toBe( 422 );
					expect( call( "/api/v1/probate-grants", "POST", grantFor( estate, application.id ), ownerToken ).status ).toBe( 422 );

					var lodged = sent( uri & "/lodge", { lodgedOn : "2026-02-01", courtReference : "2026/001", version : application.version } );

					expect( lodged.courtReference ).toBe( "2026/001" );
					expect( lodged.noticePublishedOn ).toBe( "2026-01-20" );
					expect( call( uri & "/decide", "POST", { outcome : "refused", decidedOn : "2026-01-01", outcomeNote : "X", version : lodged.version }, ownerToken ).status ).toBe( 422 );

					var asked = made( "probate-requisitions", question );

					expect( call( "/api/v1/probate-requisitions/#asked.id#/answer", "POST", { answeredOn : "2026-02-01", answer : "Early", version : 1 }, ownerToken ).status ).toBe( 422 );
					sent( "/api/v1/probate-requisitions/#asked.id#/answer", { answeredOn : "2026-02-12", answer : "Filed an affidavit", version : 1 } );
					expect( call( "/api/v1/probate-requisitions/#asked.id#", "PATCH", { details : "Rewritten", version : 2 }, ownerToken ).status ).toBe( 422 );

					// A deadline for the day to answer, once, on one of the estate's matters.
					var second   = made( "probate-requisitions", question );
					var deadline = { matterId : matter.id, remindDaysBefore : 3, version : second.version };
					var reqUri   = "/api/v1/probate-requisitions/#second.id#/deadline";

					expect( call( reqUri, "POST", { matterId : openMatter( "Not Hers", "Other" ).id, version : second.version }, ownerToken ).status ).toBe( 422 );
					expect( call( reqUri, "POST", deadline, nobodyToken ).status ).toBe( 403 );

					var withDeadline = sent( reqUri, deadline );
					var due          = read( "/api/v1/deadlines/#withDeadline.deadlineId#" );

					expect( due.dueOn ).toBe( "2027-02-10" );
					expect( due.kind ).toBe( "court" );
					expect( due.matterId ).toBe( matter.id );
					expect( due.verifiedAt ).toBe( "" );
					expect( call( reqUri, "POST", { matterId : matter.id, version : withDeadline.version }, ownerToken ).status ).toBe( 422 );
					expect( call( "/api/v1/probate-requisitions/#asked.id#/deadline", "POST", { matterId : matter.id, version : 2 }, ownerToken ).status ).toBe( 422 );

					// It follows the requisition: moved with a new day, met when answered.
					var moved = changed( "/api/v1/probate-requisitions/#second.id#", { respondBy : "2027-03-01", version : withDeadline.version } );
					var after = read( "/api/v1/deadlines/#withDeadline.deadlineId#" );

					expect( after.dueOn ).toBe( "2027-03-01" );
					expect( after.revisions.len() ).toBe( 2 );
					sent( "/api/v1/probate-requisitions/#second.id#/answer", { answeredOn : "2026-02-20", answer : "Done", version : moved.version } );
					expect( read( "/api/v1/deadlines/#withDeadline.deadlineId#" ).status ).toBe( "met" );

					made( "probate-grants", grantFor( estate, application.id ) );

					var full = read( "/api/v1/estates/#estate.id#" );

					expect( full.applications[ 1 ].status ).toBe( "granted" );
					expect( full.applications[ 1 ].requisitions[ 1 ].details ).toBe( "Explain the staple marks" );
					expect( full.grants.len() ).toBe( 1 );
					expect( call( uri & "/decide", "POST", { outcome : "withdrawn", decidedOn : "2026-04-01", outcomeNote : "X", version : 3 }, ownerToken ).status ).toBe( 422 );
				} );

				it( "records a grant someone else obtained, and an estate worked on by two matters", function(){
					var matter = openMatter( "Gary Grant", "Administration" );
					var sale   = openMatter( "Sally Sale", "Sale" );
					var estate = estateFor( matter );
					var uri    = "/api/v1/estates/#estate.id#";

					made( "probate-grants", grantFor( estate, 0 ) );
					expect( call( "/api/v1/estates", "POST", { matterId : matter.id, deceasedName : "Again", dateOfDeath : "2026-01-01" }, ownerToken ).status ).toBe( 409 );
					expect( call( uri & "/unlink", "POST", { matterId : matter.id }, ownerToken ).status ).toBe( 422 );
					expect( sent( uri & "/link", { matterId : sale.id } ).matters.len() ).toBe( 2 );
					expect( listed( "estates", { matterId : sale.id } ) ).toBe( [ estate.id ] );

					// Someone kept out of one of its matters does not see the estate at all.
					expect( call( "/api/v1/matter-access", "POST", { matterId : sale.id, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBeLT( 300 );
					expect( call( uri, "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( listed( "estates", { matterId : matter.id }, clerkToken ) ).toBeEmpty();
					expect( call( "/api/v1/estate-assets", "POST", { estateId : estate.id, kind : "other", description : "X" }, clerkToken ).status ).toBe( 404 );

					var hold = made( "legal-holds", { matterId : matter.id, reason : "Claim expected" } );

					expect( call( uri & "/unlink", "POST", { matterId : sale.id }, ownerToken ).status ).toBe( 409 );
					sent( "/api/v1/legal-holds/#hold.id#/release", { reason : "Over", version : hold.version } );
					expect( sent( uri & "/unlink", { matterId : sale.id } ).matters.len() ).toBe( 1 );
					expect( call( uri, "GET", {}, clerkToken ).status ).toBe( 200 );
				} );

			} );

			describe( "the estate account", function(){

				it( "pays beneficiaries only what an approved plan and the money available allow", function(){
					var estate = estateFor( openMatter( "Dana Distribution", "Administration" ) );
					var full   = {};
					var house  = made( "estate-assets", { estateId : estate.id, kind : "real_property", description : "House" } );
					var debt   = made( "estate-liabilities", { estateId : estate.id, creditorName : "Example Bank", description : "Loan", amount : "300.00" } );
					var ann    = made( "estate-entitlements", entitlementFor( estate, "Ann" ) );
					var bob    = made( "estate-entitlements", entitlementFor( estate, "Bob" ) );

					expect( sent( "/api/v1/estate-assets/#house.id#/value", { valuedOn : "2026-01-01", amount : "900", basis : "date_of_death", source : "Agent" } ).value ).toBe( "900.00" );
					posted( estate, { kind : "realisation", assetId : house.id, amount : "1000.00", journalDate : "2026-02-01", counterpartyName : "Buyer" } );
					posted( estate, { kind : "expense", amount : "100.00", journalDate : "2026-02-02", counterpartyName : "Funeral home", description : "Funeral" } );

					full = read( "/api/v1/estates/#estate.id#" );
					expect( full.summary.cash ).toBe( "900.00" );
					expect( full.summary.available ).toBe( "600.00" );
					expect( full.assets[ 1 ].status ).toBe( "realised" );

					var plan = made( "estate-distribution-plans", {
						estateId : estate.id, title : "Interim", reserveAmount : "50.00", reserveReason : "Tax",
						lines : [ { entitlementId : ann.id, amount : "300.00" }, { entitlementId : bob.id, amount : "251.00" } ]
					} );
					var uri = "/api/v1/estate-distribution-plans/#plan.id#";

					expect( call( uri & "/approve", "POST", { version : plan.version }, clerkToken ).status ).toBe( 403 );
					// Nobody has checked the entitlements.
					expect( call( uri & "/approve", "POST", { version : plan.version }, ownerToken ).status ).toBe( 422 );
					sent( "/api/v1/estate-entitlements/#ann.id#/verify", { version : ann.version } );
					sent( "/api/v1/estate-entitlements/#bob.id#/verify", { version : bob.version } );
					// 551 promised, and only 1000 - 100 - 300 - 50 = 550 available.
					expect( call( uri & "/approve", "POST", { version : plan.version }, ownerToken ).status ).toBe( 422 );
					expect( call( "/api/v1/estate-journals", "POST", { estateId : estate.id, kind : "distribution", distributionLineId : plan.lines[ 1 ].id, amount : "1.00", journalDate : today() }, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 422 );

					plan = changed( uri, { lines : [ { entitlementId : ann.id, amount : "300.00" }, { entitlementId : bob.id, amount : "250.00" } ], version : plan.version } );
					plan = sent( uri & "/approve", { version : plan.version } );
					expect( plan.status ).toBe( "approved" );
					expect( plan.availableAtApproval ).toBe( "550.00" );

					var toAnn = { kind : "distribution", distributionLineId : plan.lines[ 1 ].id, amount : "200.00", journalDate : today() };

					expect( posted( estate, toAnn ).counterpartyName ).toBe( "Ann" );
					toAnn.amount = "100.01";
					expect( refused( estate, toAnn ) ).toHaveKey( "amount" );

					// A debt found later holds back what the plan had promised.
					var late = made( "estate-liabilities", { estateId : estate.id, creditorName : "Late claimant", description : "Claim", amount : "300.00" } );

					toAnn.amount = "100.00";
					expect( refused( estate, toAnn ) ).toHaveKey( "amount" );
					expect( call( "/api/v1/estate-liabilities/#late.id#", "PATCH", { status : "rejected", version : late.version }, ownerToken ).status ).toBe( 422 );
					changed( "/api/v1/estate-liabilities/#late.id#", { status : "rejected", note : "Not owed", version : late.version } );
					posted( estate, toAnn );

					// Correcting a name keeps the contact behind it.
					var contactId = read( "/api/v1/matters/#full.matters[ 1 ].id#" ).clients[ 1 ].contactId;
					var known     = made( "estate-entitlements", { estateId : estate.id, contactId : contactId, entitlement : "X", basis : "will", sourceNote : "X" } );

					expect( changed( "/api/v1/estate-entitlements/#known.id#", { beneficiaryName : "Dana D", version : known.version } ).contactId ).toBe( contactId );

					// An entitlement changed after it was checked is not paid until checked again.
					var bobNow = read( "/api/v1/estates/#estate.id#" ).entitlements.filter( ( e ) => e.id == bob.id )[ 1 ];

					changed( "/api/v1/estate-entitlements/#bob.id#", { entitlement : "Half", version : bobNow.version } );
					expect( refused( estate, { kind : "distribution", distributionLineId : plan.lines[ 2 ].id, amount : "1.00", journalDate : today() } ) ).toHaveKey( "distributionLineId" );

					full = read( "/api/v1/estates/#estate.id#" );
					expect( full.summary.cash ).toBe( "600.00" );
					expect( full.summary.distributions ).toBe( "300.00" );
					expect( full.plans[ 1 ].lines[ 1 ].remaining ).toBe( "0.00" );
					expect( full.plans[ 1 ].lines[ 2 ].remaining ).toBe( "250.00" );
					balanced( estate );
				} );

				it( "lets a new plan replace the old one, whose unpaid lines lapse", function(){
					var estate = fundedEstate( "Penny Plans", "1000.00" );
					var ann    = made( "estate-entitlements", entitlementFor( estate, "Ann" ) );

					sent( "/api/v1/estate-entitlements/#ann.id#/verify", { version : ann.version } );

					var plans = [];

					for ( var name in [ "First", "Second" ] ) {
						var plan = made( "estate-distribution-plans", { estateId : estate.id, title : name, lines : [ { entitlementId : ann.id, amount : "400.00" } ] } );

						plans.append( sent( "/api/v1/estate-distribution-plans/#plan.id#/approve", { version : plan.version } ) );
					}

					var full = read( "/api/v1/estates/#estate.id#" );

					expect( full.plans.map( ( p ) => p.status ) ).toBe( [ "approved", "superseded" ] );
					expect( refused( estate, { kind : "distribution", distributionLineId : plans[ 1 ].lines[ 1 ].id, amount : "1.00", journalDate : today() } ) ).toHaveKey( "distributionLineId" );
					posted( estate, { kind : "distribution", distributionLineId : plans[ 2 ].lines[ 1 ].id, amount : "400.00", journalDate : today() } );
					expect( call( "/api/v1/estate-entitlements/#ann.id#", "DELETE", {}, ownerToken ).status ).toBe( 409 );
				} );

				it( "never overdraws cash, even back-dated, or overpays a debt", function(){
					var estate = fundedEstate( "Olga Overdraw", "500.00" );
					var debt   = made( "estate-liabilities", { estateId : estate.id, creditorName : "Example Bank", description : "Loan", amount : "400.00" } );
					var pay    = { kind : "liability_payment", liabilityId : debt.id, amount : "400.01", journalDate : "2026-02-10" };

					expect( refused( estate, pay ) ).toHaveKey( "amount" );
					pay.amount = "350.00";
					// Before the money came in.
					pay.journalDate = "2026-01-15";
					expect( refused( estate, pay ) ).toHaveKey( "amount" );
					// The same day as the money is fine.
					pay.journalDate = "2026-02-01";
					posted( estate, pay );

					var rent = { kind : "expense", amount : "151.00", journalDate : "2026-02-05", counterpartyName : "X", description : "X" };

					expect( refused( estate, rent ) ).toHaveKey( "amount" );
					rent.journalDate = "2025-12-31";
					expect( refused( estate, rent ) ).toHaveKey( "journalDate" );
					rent.amount = "0.001";
					expect( refused( estate, rent ) ).toHaveKey( "amount" );
					expect( call( "/api/v1/estate-liabilities/#debt.id#", "PATCH", { amount : "300.00", version : debt.version }, ownerToken ).status ).toBe( 422 );
					expect( call( "/api/v1/estate-liabilities/#debt.id#", "DELETE", {}, ownerToken ).status ).toBe( 409 );
					expect( read( "/api/v1/estates/#estate.id#" ).summary.debtsOwed ).toBe( "50.00" );
					balanced( estate );
				} );

				it( "posts a repeated request once, and reverses instead of editing", function(){
					var estate = fundedEstate( "Remy Reverse", "500.00" );
					var key    = createUUID();
					var input  = { estateId : estate.id, kind : "expense", amount : "20.00", journalDate : "2026-02-02", counterpartyName : "Valuer", description : "Valuation" };
					var uri    = "/api/v1/estate-journals";
					var first  = call( uri, "POST", input, ownerToken, "#PREFIX#one.test", key );
					var repeat = call( uri, "POST", input, ownerToken, "#PREFIX#one.test", key );

					expect( first.status ).toBe( 201, serializeJSON( first.body ) );
					expect( repeat.status ).toBe( 200 );
					expect( repeat.body.data.id ).toBe( first.body.data.id );
					expect( call( uri, "POST", input, ownerToken ).status ).toBe( 422 );
					for ( var difference in [ { amount : "25.00" }, { journalDate : "2026-02-03" }, { counterpartyName : "Someone else" } ] ) {
						var altered = duplicate( input );

						structAppend( altered, difference );
						expect( call( uri, "POST", altered, ownerToken, "#PREFIX#one.test", key ).status ).toBe( 409 );
					}

					input.kind = "income";
					expect( call( uri, "POST", input, ownerToken, "#PREFIX#one.test", key ).status ).toBe( 409 );
					expect( read( "/api/v1/estates/#estate.id#" ).summary.cash ).toBe( "480.00" );

					var undo   = { reason : "Wrong estate", reversedOn : "2026-02-03", version : first.body.data.version };
					var target = uri & "/#first.body.data.id#/reverse";

					expect( call( target, "POST", undo, clerkToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 403 );

					var undoKey  = createUUID();
					var reversal = call( target, "POST", undo, ownerToken, "#PREFIX#one.test", undoKey );

					expect( reversal.status ).toBe( 201, serializeJSON( reversal.body ) );
					expect( call( target, "POST", undo, ownerToken, "#PREFIX#one.test", undoKey ).status ).toBe( 200 );
					expect( call( target, "POST", { reason : "Twice", reversedOn : "2026-02-03", version : 2 }, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 422 );
					expect( call( uri & "/#reversal.body.data.id#/reverse", "POST", { reason : "Undo", reversedOn : "2026-02-03", version : 1 }, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 422 );

					var full = read( "/api/v1/estates/#estate.id#" );

					expect( full.summary.cash ).toBe( "500.00" );
					expect( full.summary.expenses ).toBe( "0.00" );
					balanced( estate );

					// Reversing the sale puts the asset back, and is recorded although cash had been spent.
					posted( estate, { kind : "expense", amount : "100.00", journalDate : "2026-02-05", counterpartyName : "X", description : "X" } );

					var sale = full.journals.filter( ( j ) => j.kind == "realisation" )[ 1 ];

					expect( call( uri & "/#sale.id#/reverse", "POST", { reason : "Sale fell through", reversedOn : "2026-02-06", version : sale.version }, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 201 );
					full = read( "/api/v1/estates/#estate.id#" );
					expect( full.summary.cash ).toBe( "-100.00" );
					expect( full.assets[ 1 ].status ).toBe( "held" );
					expect( queryExecute( "SELECT COUNT(*) AS n FROM api_change_log WHERE firm_id = :f AND resource_type = 'estate_journal' AND resource_id = :id", { f : firm.getId(), id : sale.id } ).n ).toBe( 2 );
				} );

				it( "hands an asset over as it is, only with approval, and leaves joint assets alone", function(){
					var estate = estateFor( openMatter( "Kim Kind", "Administration" ) );
					var ring   = made( "estate-assets", { estateId : estate.id, kind : "personal", description : "Ring" } );
					var ann    = made( "estate-entitlements", entitlementFor( estate, "Ann" ) );
					var uri    = "/api/v1/estate-assets/#ring.id#/transfer";
					var input  = { entitlementId : ann.id, amount : "250.00", journalDate : "2026-02-01" };

					expect( call( "/api/v1/estate-assets", "POST", { estateId : estate.id, kind : "bank_account", description : "Joint", inEstate : false }, ownerToken ).status ).toBe( 422 );

					var joint = made( "estate-assets", { estateId : estate.id, kind : "bank_account", description : "Joint", inEstate : false, ownershipNote : "Held with Ann" } );

					expect( joint.inEstate ).toBeFalse();
					expect( refused( estate, { kind : "realisation", assetId : joint.id, amount : "1.00", journalDate : "2026-02-01", counterpartyName : "X" } ) ).toHaveKey( "assetId" );
					expect( call( uri, "POST", input, clerkToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 403 );
					expect( call( uri, "POST", input, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 422 );
					sent( "/api/v1/estate-entitlements/#ann.id#/verify", { version : ann.version } );
					expect( call( uri, "POST", input, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 201 );
					expect( call( uri, "POST", input, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 422 );

					var full = read( "/api/v1/estates/#estate.id#" );

					expect( full.assets[ 1 ].status ).toBe( "transferred" );
					expect( full.summary.cash ).toBe( "0.00" );
					expect( full.summary.distributions ).toBe( "250.00" );
					expect( call( "/api/v1/estate-assets/#ring.id#", "DELETE", {}, ownerToken ).status ).toBe( 409 );
					expect( call( "/api/v1/estate-assets/#joint.id#", "DELETE", {}, ownerToken ).status ).toBe( 204 );
					balanced( estate );
				} );

			} );

			describe( "the account for its beneficiaries", function(){

				beforeEach( function(){
					variables.accountPrint = getInstance( "EstateAccountPrint@estates" );
					variables.accountPage  = getInstance( "EstateAccountPage@estates" );
				} );

				it( "adds up to the estate's own account, leaving out what was reversed or is not the estate's", function(){
					var estate = fundedEstate( "Ada Account", "10000.00" );

					made( "estate-assets", { estateId : estate.id, kind : "bank_account", description : "Joint savings", inEstate : false, ownershipNote : "Held with Ann" } );
					made( "estate-assets", { estateId : estate.id, kind : "other", description : "Boat <b>" } );
					posted( estate, { kind : "income", amount : "50.10", journalDate : "2026-02-03", counterpartyName : "Example Bank", description : "Interest" } );
					posted( estate, { kind : "expense", amount : "0.20", journalDate : "2026-02-02", counterpartyName : "Valuer", description : "Valuation" } );

					var wrong = posted( estate, { kind : "expense", amount : "77.00", journalDate : "2026-02-02", counterpartyName : "Mistake", description : "Wrong estate" } );

					expect( call( "/api/v1/estate-journals/#wrong.id#/reverse", "POST", { reason : "Wrong", reversedOn : "2026-02-04", version : wrong.version }, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 201 );

					var loan = made( "estate-liabilities", { estateId : estate.id, creditorName : "Lender", description : "Loan", amount : "300.00" } );
					var claim = made( "estate-liabilities", { estateId : estate.id, creditorName : "Doubtful", description : "Claim", amount : "999.00" } );

					posted( estate, { kind : "liability_payment", liabilityId : loan.id, amount : "100.00", journalDate : "2026-02-05" } );
					changed( "/api/v1/estate-liabilities/#claim.id#", { status : "rejected", note : "Not owed", version : claim.version } );

					var account = accountPrint.statement( firm.getId(), ownerUser, estate.id, {} );
					var full    = read( "/api/v1/estates/#estate.id#" ).summary;

					expect( account.totals.moneyIn ).toBe( "10050.10" );
					expect( account.totals.moneyOut ).toBe( "100.20" );
					expect( account.totals.inHand ).toBe( full.cash );
					expect( account.totals.debtsOwed ).toBe( "200.00" );
					expect( account.totals.left ).toBe( full.available );
					expect( account.assets.map( ( a ) => a.description ) ).toBe( [ "Savings", "Boat <b>" ] );
					expect( account.assets.map( ( a ) => a.status ) ).toBe( [ "realised", "held" ] );

					var html = accountPage.html( account, { "name" : "Firm & Co", "abn" : "", "lines" : [] } );

					expect( html ).toInclude( "$9,949.90" );
					expect( html ).toInclude( "Boat &lt;b&gt;" );
					expect( html ).notToInclude( "Mistake" );
					expect( html ).notToInclude( "Doubtful" );
					expect( html ).notToInclude( "Joint savings" );
				} );

				it( "names no other beneficiary in one beneficiary's copy, and still adds up", function(){
					var estate  = fundedEstate( "Bea Beneficiary", "1000.00" );
					var annId   = queryExecute( "SELECT id FROM contacts WHERE firm_id = :f ORDER BY id LIMIT 1", { f : firm.getId() } ).id;
					var ring    = made( "estate-assets", { estateId : estate.id, kind : "personal", description : "Ring" } );
					var ann     = made( "estate-entitlements", { estateId : estate.id, contactId : annId, beneficiaryName : "Ann Able", entitlement : "Half", basis : "will", sourceNote : "Clause 4" } );
					var annToo  = made( "estate-entitlements", { estateId : estate.id, contactId : annId, beneficiaryName : "Ann Able", entitlement : "The ring", basis : "will", sourceNote : "Clause 5" } );
					var bob     = made( "estate-entitlements", entitlementFor( estate, "Bob Baker" ) );

					for ( var one in [ ann, annToo, bob ] ) {
						sent( "/api/v1/estate-entitlements/#one.id#/verify", { version : one.version } );
					}

					var plan = made( "estate-distribution-plans", {
						estateId : estate.id, title : "Plan", reserveAmount : "100.00", reserveReason : "Secret reason",
						lines : [ { entitlementId : ann.id, amount : "400.00" }, { entitlementId : bob.id, amount : "300.00" } ]
					} );

					plan = sent( "/api/v1/estate-distribution-plans/#plan.id#/approve", { version : plan.version } );

					var lines = read( "/api/v1/estates/#estate.id#" ).plans[ 1 ].lines;

					for ( var line in lines ) {
						posted( estate, { kind : "distribution", distributionLineId : line.id, amount : line.amount, journalDate : today() } );
					}

					expect( call( "/api/v1/estate-assets/#ring.id#/transfer", "POST", { entitlementId : annToo.id, amount : "250.00", journalDate : "2026-02-01" }, ownerToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 201 );

					var from    = { "name" : "Firm", "abn" : "", "lines" : [] };
					var all     = accountPage.html( accountPrint.statement( firm.getId(), ownerUser, estate.id, {} ), from );
					var account = accountPrint.statement( firm.getId(), ownerUser, estate.id, { entitlementId : ann.id } );
					var hers    = accountPage.html( account, from );

					expect( all ).toInclude( "Ann Able" );
					expect( all ).toInclude( "Bob Baker" );
					expect( all ).notToInclude( "Secret reason" );
					expect( hers ).toInclude( "Prepared for" );
					expect( hers ).toInclude( "Ann Able" );
					expect( hers ).notToInclude( "Bob" );
					expect( hers ).toInclude( "Other beneficiaries" );
					expect( account.paid.len() ).toBe( 1 );
					expect( account.paidOthers ).toBe( "300.00" );
					// The ring was hers under her other entitlement.
					expect( account.handedOver.len() ).toBe( 1 );
					expect( account.handedOverOthers ).toBe( "0.00" );
					expect( account.totals.paid ).toBe( "700.00" );
					expect( account.totals.inHand ).toBe( "300.00" );
					expect( account.totals.left ).toBe( "200.00" );

					// A typed name with no contact is that one entry only.
					expect( accountPrint.statement( firm.getId(), ownerUser, estate.id, { entitlementId : bob.id } ).paidOthers ).toBe( "400.00" );
				} );

				it( "is a real PDF, for those who may see the estate, in their own firm", function(){
					var estate = fundedEstate( "Pat Printed", "500.00" );
					var second = fundedEstate( "Sam Second", "500.00" );
					var ann    = made( "estate-entitlements", entitlementFor( second, "Ann" ) );
					var uri    = "/api/v1/estate-account-pdfs/#estate.id#";
					var file   = accountPrint.pdf( firm.getId(), ownerUser, estate.id, {} );

					expect( left( charsetEncode( file.bytes, "iso-8859-1" ), 5 ) ).toBe( "%PDF-" );
					expect( file.name ).toBe( "Estate account - Dora Deceased.pdf" );
					expect( call( uri, "GET", {}, clerkToken ).status ).toBe( 200 );
					expect( call( uri, "GET", {}, nobodyToken ).status ).toBe( 403 );
					expect( call( uri, "GET", {}, otherOwnerToken, THEIRS ).status ).toBe( 404 );
					expect( call( "/api/v1/estate-account-pdfs/0", "GET", {}, ownerToken ).status ).toBe( 404 );
					// A beneficiary of another estate.
					expect( call( uri, "GET", { entitlementId : ann.id }, ownerToken ).status ).toBe( 422 );

					call( "/api/v1/matter-access", "POST", { matterId : estate.matters[ 1 ].id, userId : clerk.getId(), access : "deny" }, ownerToken );
					expect( call( uri, "GET", {}, clerkToken ).status ).toBe( 404 );
				} );

			} );

			describe( "closing and keeping out", function(){

				it( "tells the closing checks what is unfinished, without amounts", function(){
					var matter = openMatter( "Cleo Closing", "Administration" );
					var will   = made( "wills", willFor( matter ) );

					made( "custody-records", custodyFor( matter, will.id ) );

					var estate = estateFor( matter );

					made( "estate-liabilities", { estateId : estate.id, creditorName : "Example Bank", description : "Loan", amount : "123.45" } );

					var checks = {};

					for ( var found in made( "matter-closures", { matterId : matter.id, outcome : "Done" } ).checks ) {
						checks[ found.checkKey ] = found;
					}

					expect( checks.wills.result ).toBe( "attention" );
					expect( checks.safe_custody.result ).toBe( "attention" );
					expect( checks.estate.result ).toBe( "attention" );
					expect( checks.estate.detail ).toInclude( "Debts outstanding: 1" );
					expect( checks.estate.detail ).notToInclude( "123" );

					queryExecute( "UPDATE matters SET status = 'closed', closed_on = '2026-02-20' WHERE id = :id", { id : matter.id } );
					expect( call( "/api/v1/estate-assets", "POST", { estateId : estate.id, kind : "other", description : "Late" }, ownerToken ).status ).toBe( 422 );
					expect( call( "/api/v1/wills/#will.id#", "PATCH", { otherWishes : "Late", version : will.version }, ownerToken ).status ).toBe( 422 );
				} );

				it( "shows and changes nothing for another firm, or for someone without permission", function(){
					var matter      = openMatter( "Ivy Isolation", "Administration" );
					var will        = made( "wills", willFor( matter ) );
					var record      = made( "custody-records", custodyFor( matter, will.id ) );
					var estate      = fundedEstate( "Ida Isolation", "500.00" );
					var application = made( "probate-applications", { estateId : estate.id, grantKind : "probate", applicantNames : "Ida", courtName : "Example Court" } );

					sent( "/api/v1/probate-applications/#application.id#/lodge", { lodgedOn : "2026-02-01", version : 1 } );

					var question = made( "probate-requisitions", { applicationId : application.id, raisedOn : "2026-02-10", details : "Why?" } );
					var granted  = made( "probate-grants", grantFor( estate, 0 ) );
					var debt     = made( "estate-liabilities", { estateId : estate.id, creditorName : "Bank", description : "Loan", amount : "1.00" } );
					var ann      = made( "estate-entitlements", entitlementFor( estate, "Ann" ) );
					var plan     = made( "estate-distribution-plans", { estateId : estate.id, title : "Plan", lines : [ { entitlementId : ann.id, amount : "1.00" } ] } );
					var before   = read( "/api/v1/estates/#estate.id#" );
					var asset    = before.assets[ 1 ];
					var journal  = before.journals[ 1 ];

					var tries = [
						[ "GET", "wills/#will.id#", {} ],
						[ "PATCH", "wills/#will.id#", { otherWishes : "X", version : 1 } ],
						[ "POST", "wills/#will.id#/approve", { version : 1 } ],
						[ "POST", "wills/#will.id#/redraft", { version : 1 } ],
						[ "POST", "wills/#will.id#/sign", { signedOn : "2026-02-01", version : 1 } ],
						[ "POST", "wills/#will.id#/retire", { retiredOn : "2026-02-01", reason : "X", version : 1 } ],
						[ "GET", "custody-records/#record.id#", {} ],
						[ "PATCH", "custody-records/#record.id#", { location : "X", version : 1 } ],
						[ "POST", "custody-records/#record.id#/release", { releasedOn : "2026-03-01", releasedTo : "X", releaseAuthority : "X", version : 1 } ],
						[ "GET", "estates/#estate.id#", {} ],
						[ "PATCH", "estates/#estate.id#", { note : "X", version : 1 } ],
						[ "POST", "estates/#estate.id#/link", { matterId : matter.id } ],
						[ "POST", "estates/#estate.id#/unlink", { matterId : matter.id } ],
						[ "PATCH", "probate-applications/#application.id#", { note : "X", version : 2 } ],
						[ "POST", "probate-applications/#application.id#/lodge", { lodgedOn : "2026-02-01", version : 2 } ],
						[ "POST", "probate-applications/#application.id#/decide", { outcome : "refused", decidedOn : "2026-03-01", outcomeNote : "X", version : 2 } ],
						[ "PATCH", "probate-requisitions/#question.id#", { details : "X", version : 1 } ],
						[ "POST", "probate-requisitions/#question.id#/answer", { answeredOn : "2026-03-01", answer : "X", version : 1 } ],
						[ "PATCH", "probate-grants/#granted.id#", { note : "X", version : 1 } ],
						[ "PATCH", "estate-assets/#asset.id#", { description : "X", version : 1 } ],
						[ "DELETE", "estate-assets/#asset.id#", {} ],
						[ "POST", "estate-assets/#asset.id#/value", { valuedOn : "2026-02-01", amount : "1", basis : "current", source : "X" } ],
						[ "POST", "estate-assets/#asset.id#/transfer", { entitlementId : ann.id, amount : "1", journalDate : "2026-02-01" } ],
						[ "PATCH", "estate-liabilities/#debt.id#", { description : "X", version : 1 } ],
						[ "DELETE", "estate-liabilities/#debt.id#", {} ],
						[ "PATCH", "estate-entitlements/#ann.id#", { entitlement : "X", version : 1 } ],
						[ "DELETE", "estate-entitlements/#ann.id#", {} ],
						[ "POST", "estate-entitlements/#ann.id#/verify", { version : 1 } ],
						[ "PATCH", "estate-distribution-plans/#plan.id#", { title : "X", version : 1 } ],
						[ "POST", "estate-distribution-plans/#plan.id#/approve", { version : 1 } ],
						[ "POST", "estate-distribution-plans/#plan.id#/discard", { version : 1 } ],
						[ "POST", "estate-journals/#journal.id#/reverse", { reason : "X", reversedOn : "2026-02-03", version : 1 } ],
						[ "POST", "wills", { matterId : matter.id, clientId : matter.clients[ 1 ].clientId } ],
						[ "POST", "custody-records", custodyFor( matter, will.id ) ],
						[ "POST", "estates", { matterId : matter.id, deceasedName : "X", dateOfDeath : "2026-01-01" } ],
						[ "POST", "probate-applications", { estateId : estate.id, grantKind : "probate", applicantNames : "X", courtName : "X" } ],
						[ "POST", "probate-requisitions", { applicationId : application.id, raisedOn : "2026-02-10", details : "X" } ],
						[ "POST", "probate-grants", grantFor( estate, 0 ) ],
						[ "POST", "estate-assets", { estateId : estate.id, kind : "other", description : "X" } ],
						[ "POST", "estate-liabilities", { estateId : estate.id, creditorName : "X", description : "X", amount : "1" } ],
						[ "POST", "estate-entitlements", entitlementFor( estate, "X" ) ],
						[ "POST", "estate-distribution-plans", { estateId : estate.id, title : "X", lines : [ { entitlementId : ann.id, amount : "1" } ] } ],
						[ "POST", "estate-journals", { estateId : estate.id, kind : "income", amount : "1", journalDate : "2026-02-03", counterpartyName : "X", description : "X" } ]
					];

					for ( var one in tries ) {
						var label = one[ 1 ] & " " & one[ 2 ];

						expect( call( "/api/v1/" & one[ 2 ], one[ 1 ], one[ 3 ], otherOwnerToken, THEIRS, createUUID() ).status ).toBe( 404, label );
						expect( call( "/api/v1/" & one[ 2 ], one[ 1 ], one[ 3 ], nobodyToken, "#PREFIX#one.test", createUUID() ).status ).toBe( 403, label );
					}

					for ( var register in [ "wills", "custody-records", "estates" ] ) {
						expect( call( "/api/v1/" & register, "GET", {}, otherOwnerToken, THEIRS ).body.data ).toBeEmpty();
						expect( call( "/api/v1/" & register, "GET", {}, nobodyToken ).status ).toBe( 403 );
					}

					expect( serializeJSON( read( "/api/v1/estates/#estate.id#" ) ) ).toBe( serializeJSON( before ) );
					expect( read( "/api/v1/wills/#will.id#" ).version ).toBe( 1 );
					expect( read( "/api/v1/custody-records/#record.id#" ).version ).toBe( 1 );

					var contactId = matter.clients[ 1 ].contactId;

					expect( call( "/api/v1/wills/#will.id#", "PATCH", { appointments : [ { role : "executor", contactId : 999999999 } ], version : 1 }, ownerToken ).status ).toBe( 422 );
					expect( changed( "/api/v1/wills/#will.id#", { appointments : [ { role : "executor", contactId : contactId } ], version : 1 } ).appointments[ 1 ].personName ).toBe( "Ivy Isolation" );
				} );

				it( "hides wills and originals from someone walled out of the matter", function(){
					var matter = openMatter( "Wes Walled", "Will" );
					var will   = made( "wills", willFor( matter ) );
					var record = made( "custody-records", custodyFor( matter, will.id ) );
					var estate = made( "estates", { matterId : openMatter( "Other Matter", "Probate" ).id, deceasedName : "Wes Walled", dateOfDeath : "2026-01-01", willId : will.id } );

					expect( estate.willId ).toBe( will.id );
					expect( call( "/api/v1/matter-access", "POST", { matterId : matter.id, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBeLT( 300 );
					expect( call( "/api/v1/wills/#will.id#", "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/custody-records/#record.id#", "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( listed( "wills", { q : "Wes" }, clerkToken ) ).toBeEmpty();
					expect( listed( "custody-records", { q : "Wes" }, clerkToken ) ).toBeEmpty();
					// The estate is on another matter, so it shows, but not that a will exists.
					expect( call( "/api/v1/estates/#estate.id#", "GET", {}, clerkToken ).body.data.willId ).toBe( "" );
					// Saving the form they were shown does not unlink the will they cannot see.
					expect( call( "/api/v1/estates/#estate.id#", "PATCH", { willId : "", note : "Seen", version : estate.version }, clerkToken ).status ).toBe( 200 );
					expect( read( "/api/v1/estates/#estate.id#" ).willId ).toBe( will.id );

					for ( var one in [ [ "wills/#will.id#", "PATCH" ], [ "wills/#will.id#/retire", "POST" ], [ "custody-records/#record.id#", "PATCH" ], [ "custody-records/#record.id#/release", "POST" ] ] ) {
						expect( call( "/api/v1/" & one[ 1 ], one[ 2 ], { version : 1 }, clerkToken ).status ).toBe( 404, one[ 1 ] );
					}
				} );

				it( "does not tell the timeline of one matter about an estate hidden by another", function(){
					var matter = openMatter( "Tia Timeline", "Sale" );
					var hidden = openMatter( "Hal Hidden", "Administration" );
					var estate = estateFor( hidden );

					sent( "/api/v1/estates/#estate.id#/link", { matterId : matter.id } );
					call( "/api/v1/matter-access", "POST", { matterId : hidden.id, userId : clerk.getId(), access : "deny" }, ownerToken );
					made( "probate-grants", grantFor( estate, 0 ) );

					var lines = serializeJSON( call( "/api/v1/matters/#matter.id#", "GET", {}, clerkToken ).body.data.timeline );

					expect( lines ).toInclude( "Estate record changed" );
					expect( lines ).notToInclude( "Dora Deceased" );
					expect( lines ).notToInclude( "Grant" );
				} );

				it( "refuses another firm's records inside our own", function(){
					// Theirs, as far as the other firm is concerned: everything of firm one.
					var matter  = openMatter( "Fay Foreign", "Administration" );
					var will    = made( "wills", willFor( matter ) );
					var estate  = fundedEstate( "Finn Foreign", "500.00" );
					var ann     = made( "estate-entitlements", entitlementFor( estate, "Ann" ) );
					var debt    = made( "estate-liabilities", { estateId : estate.id, creditorName : "Bank", description : "Loan", amount : "5.00" } );
					var applied = made( "probate-applications", { estateId : estate.id, grantKind : "probate", applicantNames : "X", courtName : "X" } );
					var asset   = made( "estate-assets", { estateId : estate.id, kind : "other", description : "Boat" } );
					var contact = matter.clients[ 1 ].contactId;

					// Two's own estate, on its own matter.
					var enquiry = intakeService.create( other.getId(), { parties : [ { givenNames : "Two", familyName : "Client" } ] } );
					var check   = conflictService.run( other.getId(), enquiry.id, { id : otherOwner.getId(), name : "Other" } );

					conflictService.decide( other.getId(), check.id, { outcome : "no_conflict", reasons : "Checked." }, { id : otherOwner.getId(), name : "Other" } );
					intakeService.accept( other.getId(), enquiry.id, 0 );

					var asTwo   = ( path, input ) => call( "/api/v1/" & path, "POST", input, otherOwnerToken, THEIRS, createUUID() );
					var mine    = asTwo( "matters", { enquiryId : enquiry.id, title : "Two" } ).body.data;
					var own     = asTwo( "estates", { matterId : mine.id, deceasedName : "X", dateOfDeath : "2026-01-01" } ).body.data;
					var ownAsset = asTwo( "estate-assets", { estateId : own.id, kind : "other", description : "X" } ).body.data;

					for ( var one in [
						[ "wills", { matterId : mine.id, clientId : mine.clients[ 1 ].clientId, appointments : [ { role : "executor", contactId : contact } ] } ],
						[ "custody-records", { matterId : mine.id, willId : will.id, kind : "will", description : "X", ownerName : "X", location : "X", receivedOn : "2026-02-01", receivedFrom : "X" } ],
						[ "estates/#own.id#/link", { matterId : matter.id } ],
						[ "estate-entitlements", { estateId : own.id, contactId : contact, entitlement : "X", basis : "will", sourceNote : "X" } ],
						[ "estate-distribution-plans", { estateId : own.id, title : "X", lines : [ { entitlementId : ann.id, amount : "1" } ] } ],
						[ "estate-assets/#ownAsset.id#/transfer", { entitlementId : ann.id, amount : "1", journalDate : "2026-02-01" } ],
						[ "estate-journals", { estateId : own.id, kind : "realisation", assetId : asset.id, amount : "1", journalDate : "2026-02-01", counterpartyName : "X" } ],
						[ "estate-journals", { estateId : own.id, kind : "liability_payment", liabilityId : debt.id, amount : "1", journalDate : "2026-02-01" } ]
					] ) {
						var res = asTwo( one[ 1 ], one[ 2 ] );

						expect( res.status ).toBe( 422, one[ 1 ] & serializeJSON( res.body ) );
					}

					var grant = asTwo( "probate-grants", grantFor( own, applied.id ) );

					expect( [ 404, 422 ] ).toInclude( grant.status );
					expect( call( "/api/v1/estates/#own.id#", "PATCH", { willId : will.id, version : own.version }, otherOwnerToken, THEIRS ).status ).toBe( 422 );
					expect( call( "/api/v1/estates/#own.id#", "PATCH", { contactId : contact, version : own.version }, otherOwnerToken, THEIRS ).status ).toBe( 422 );
				} );

			} );

		} );
	}

	/* ------------------------------------------------------------- helpers */

	private struct function made( required string path, required struct input ){
		var res = call( "/api/v1/" & arguments.path, "POST", arguments.input, ownerToken );

		expect( res.status ).toBe( 201, arguments.path & serializeJSON( res.body ) );

		return res.body.data;
	}

	/** A command that must work. */
	private struct function sent( required string uri, required struct input ){
		var res = call( arguments.uri, "POST", arguments.input, ownerToken );

		expect( res.status ).toBe( 200, arguments.uri & serializeJSON( res.body ) );

		return res.body.data;
	}

	private struct function changed( required string uri, required struct input ){
		var res = call( arguments.uri, "PATCH", arguments.input, ownerToken );

		expect( res.status ).toBe( 200, arguments.uri & serializeJSON( res.body ) );

		return res.body.data;
	}

	private struct function read( required string uri ){
		var res = call( arguments.uri, "GET", {}, ownerToken );

		expect( res.status ).toBe( 200, arguments.uri & serializeJSON( res.body ) );

		return res.body.data;
	}

	private array function listed( required string path, required struct filters, string token = ownerToken ){
		var res = call( "/api/v1/" & arguments.path, "GET", arguments.filters, arguments.token );

		expect( res.status ).toBe( 200, serializeJSON( res.body ) );

		return res.body.data.map( ( r ) => r.id );
	}

	private struct function entry( required struct estate, required struct input ){
		var given = duplicate( arguments.input );

		given[ "estateId" ] = arguments.estate.id;

		return call( "/api/v1/estate-journals", "POST", given, ownerToken, "#PREFIX#one.test", createUUID() );
	}

	private struct function posted( required struct estate, required struct input ){
		var res = entry( arguments.estate, arguments.input );

		expect( res.status ).toBe( 201, serializeJSON( res.body ) );

		return res.body.data;
	}

	/** The fields an entry was refused for. */
	private struct function refused( required struct estate, required struct input ){
		var res = entry( arguments.estate, arguments.input );

		expect( res.status ).toBe( 422, serializeJSON( res.body ) );

		return res.body.error.fieldErrors;
	}

	/** Every journal of the estate has equal debits and credits, and each equals its amount. */
	private function balanced( required struct estate ){
		var off = queryExecute(
			"SELECT j.id FROM estate_journals j LEFT JOIN estate_journal_lines l ON l.journal_id = j.id
			 WHERE j.estate_id = :id GROUP BY j.id, j.amount
			 HAVING COALESCE( SUM( l.debit ), 0 ) <> j.amount OR COALESCE( SUM( l.credit ), 0 ) <> j.amount",
			{ id : arguments.estate.id }
		);

		expect( off.recordCount ).toBe( 0 );
	}

	private string function today(){
		return getInstance( "MatterClock@matters" ).today();
	}

	private struct function willFor( required struct matter ){
		return {
			matterId     : arguments.matter.id,
			clientId     : arguments.matter.clients[ 1 ].clientId,
			appointments : [ { role : "executor", personName : "Eddie Executor" } ],
			gifts        : [ { kind : "money", description : "A gift", amount : "5000", recipientName : "Example Charity" } ],
			residue      : [
				{ recipientName : "A", shareNumerator : 1, shareDenominator : 3 },
				{ recipientName : "B", shareNumerator : 1, shareDenominator : 3 },
				{ recipientName : "C", shareNumerator : 1, shareDenominator : 3 }
			]
		};
	}

	private struct function approvedTemplate( required string body ){
		var template = made( "document-templates", { name : "Template #createUUID()#", body : arguments.body } );

		return sent( "/api/v1/document-templates/#template.id#/approve", { versionId : template.versions[ 1 ].id } );
	}

	/** The text inside the Word file of a document's newest version, read from the store. */
	private string function wordText( required struct document ){
		var file = queryExecute(
			"SELECT f.storage_key FROM stored_files f JOIN document_version_files v ON v.stored_file_id = f.id WHERE v.document_version_id = :id AND v.role = 'original'",
			{ id : arguments.document.versions[ 1 ].id }
		);
		var bytes = fileReadBinary( getInstance( "FileStore@documents" ).pathOf( firm.getId(), file.storage_key ) );
		var zip   = createObject( "java", "java.util.zip.ZipInputStream" ).init( createObject( "java", "java.io.ByteArrayInputStream" ).init( bytes ) );
		var entry = zip.getNextEntry();

		while ( !isNull( entry ) && entry.getName() != "word/document.xml" ) {
			entry = zip.getNextEntry();
		}

		return reReplace( createObject( "java", "java.util.Scanner" ).init( zip, "UTF-8" ).useDelimiter( "\A" ).next(), "<[^>]+>", "", "all" );
	}

	private struct function custodyFor( required struct matter, required numeric willId ){
		return {
			matterId     : arguments.matter.id,
			willId       : arguments.willId,
			kind         : "will",
			description  : "Original will",
			ownerName    : arguments.matter.clients[ 1 ].name,
			location     : "Safe 1",
			receivedOn   : "2026-02-01",
			receivedFrom : "The client"
		};
	}

	private struct function estateFor( required struct matter ){
		return made( "estates", { matterId : arguments.matter.id, deceasedName : "Dora Deceased", dateOfDeath : "2026-01-01" } );
	}

	private struct function grantFor( required struct estate, required numeric applicationId ){
		return {
			estateId      : arguments.estate.id,
			applicationId : arguments.applicationId,
			grantKind     : "probate",
			grantedOn     : "2026-03-01",
			grantedTo     : "Pia Probate",
			courtName     : "Example Court"
		};
	}

	private struct function entitlementFor( required struct estate, required string name ){
		return { estateId : arguments.estate.id, beneficiaryName : arguments.name, entitlement : "A share", basis : "will", sourceNote : "Clause 4" };
	}

	/** An estate whose one asset was sold for this much on 1 February. */
	private struct function fundedEstate( required string clientName, required string amount ){
		var estate = estateFor( openMatter( arguments.clientName, "Administration" ) );
		var asset  = made( "estate-assets", { estateId : estate.id, kind : "bank_account", description : "Savings" } );

		posted( estate, { kind : "realisation", assetId : asset.id, amount : arguments.amount, journalDate : "2026-02-01", counterpartyName : "Example Bank" } );

		return estate;
	}

	private struct function openMatter( required string clientName, required string title ){
		var enquiry = intakeService.create( firm.getId(), { parties : [ { givenNames : listFirst( arguments.clientName, " " ), familyName : listRest( arguments.clientName, " " ) } ] } );
		var check   = conflictService.run( firm.getId(), enquiry.id, ownerUser );

		conflictService.decide( firm.getId(), check.id, { outcome : "no_conflict", reasons : "Checked." }, ownerUser );
		intakeService.accept( firm.getId(), enquiry.id, 0 );

		var res = call( "/api/v1/matters", "POST", { enquiryId : enquiry.id, title : arguments.title }, ownerToken );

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

	private function cleanup(){
		var firmIds = "SELECT id FROM firms WHERE slug LIKE :p";

		for ( var tableName in [ "generation_runs", "documents", "stored_files", "document_templates", "clauses", "estates" ] ) {
			queryExecute( "DELETE FROM `#tableName#` WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		}

		queryExecute( "DELETE FROM matters WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "DELETE FROM firms WHERE slug LIKE :p", { p : PREFIX & "%" } );
	}

}
