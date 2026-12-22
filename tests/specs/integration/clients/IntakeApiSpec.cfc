/**
 * Intake, conflict checks and identity (plan modules B01 and B02, and the
 * VOI and authority records of A04): an enquiry is checked against the
 * firm's own records, a lawyer decides, and only then is it accepted and
 * converted to clients, once.
 *
 * Fixtures are invented names, `example.test` addresses and 0400 000 xxx
 * numbers. Document numbers are made up; only their last four are sent.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-intake-";

	function beforeAll(){
		super.beforeAll();
		variables.tokens          = getInstance( "ApiTokenService@core" );
		variables.firms           = getInstance( "FirmService@core" );
		variables.users           = getInstance( "UserService@core" );
		variables.roles           = getInstance( "RoleService@core" );
		variables.contactService  = getInstance( "ContactService@clients" );
		variables.clientService   = getInstance( "ClientService@clients" );
		variables.intakeService   = getInstance( "IntakeService@clients" );
		variables.conflictService = getInstance( "ConflictService@clients" );
		cleanup();

		variables.firm  = firms.createFirm( name = "Intake One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Intake Two", slug = PREFIX & "two" );
		firms.addDomain( firm.getId(), "#PREFIX#one.test", true );
		firms.addDomain( other.getId(), "#PREFIX#two.test", true );
		roles.seedDefaultRolesForFirm( firm.getId() );
		roles.seedDefaultRolesForFirm( other.getId() );

		variables.owner = users.createUser( firm.getId(), "Owner", "o@#PREFIX#one.test", "demo-password-123" );
		users.assignRole( owner.getId(), roles.getRoleBySlugForFirm( "owner", firm.getId() ).getId() );
		variables.clerk = users.createUser( firm.getId(), "Clerk", "c@#PREFIX#one.test", "demo-password-123" );
		users.assignRole( clerk.getId(), roles.getRoleBySlugForFirm( "staff", firm.getId() ).getId() );
		variables.otherOwner = users.createUser( other.getId(), "Other", "o@#PREFIX#two.test", "demo-password-123" );
		users.assignRole( otherOwner.getId(), roles.getRoleBySlugForFirm( "owner", other.getId() ).getId() );

		variables.ownerToken      = tokens.issue( firmId = firm.getId(), userId = owner.getId(), name = "Owner" ).getPlainToken();
		variables.clerkToken      = tokens.issue( firmId = firm.getId(), userId = clerk.getId(), name = "Clerk" ).getPlainToken();
		variables.otherOwnerToken = tokens.issue( firmId = other.getId(), userId = otherOwner.getId(), name = "Other" ).getPlainToken();
	}

	function afterAll(){
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "Intake, conflict checks and identity", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			describe( "enquiries", function(){

				it( "takes an enquiry with its parties, and refuses one without", function(){
					var res = call(
						"/api/v1/enquiries",
						"POST",
						{
							source  : "phone",
							summary : "Wants a will.",
							parties : [
								{ givenNames : "Avery", familyName : "Quill", email : "avery@example.test" },
								{ role : "other_party", kind : "organisation", organisationName : "Quill Widgets Pty Ltd" }
							]
						},
						clerkToken
					);

					expect( res.status ).toBe( 201 );
					expect( res.body.data.status ).toBe( "open" );
					expect( res.body.data.parties.len() ).toBe( 2 );
					expect( res.body.data.parties[ 1 ].label ).toBe( "Avery Quill" );
					expect( res.body.data.parties[ 1 ].role ).toBe( "prospective_client" );
					expect( res.body.data.parties[ 2 ].label ).toBe( "Quill Widgets Pty Ltd" );
					expect( res.body.data.clearance.cleared ).toBeFalse();

					expect( call( "/api/v1/enquiries", "POST", { summary : "No one" }, clerkToken ).status ).toBe( 422 );

					var bad = call( "/api/v1/enquiries", "POST", { parties : [ { kind : "individual" } ] }, clerkToken );

					expect( bad.status ).toBe( 422 );
					expect( bad.body.error.fieldErrors ).toHaveKey( "parties" );

					var listed = call( "/api/v1/enquiries?q=Quill&status=open", "GET", {}, clerkToken );

					expect( listed.status ).toBe( 200 );
					expect( listed.body.data.len() ).toBeGTE( 1 );
				} );

				it( "finds a client by name, phone, relationship and an earlier enquiry", function(){
					var robert = contactService.create(
						firm.getId(),
						{
							kind       : "individual",
							individual : { givenNames : "Rowan", familyName : "Thistlewood" },
							phones     : [ { kind : "mobile", number : "0400 000 777" } ]
						}
					);
					var spouse = contactService.create( firm.getId(), { kind : "individual", individual : { givenNames : "Pat", familyName : "Ferncastle" } } );

					contactService.createRelationship( firm.getId(), { contactId : robert.id, relatedContactId : spouse.id, relationship : "spouse" } );
					clientService.create( firm.getId(), { contactId : robert.id } );

					// The same name at the other firm must not show up.
					contactService.create( other.getId(), { kind : "individual", individual : { givenNames : "Rowan", familyName : "Thistlewood" } } );

					var earlier = makeEnquiry( [ { givenNames : "Morgan", familyName : "Underhill" } ] );
					var current = makeEnquiry( [
						{ givenNames : "Rowan", familyName : "Thistlewood" },
						{ role : "other_party", givenNames : "Bobbie", familyName : "Unrelated", phone : "+61 400 000 777" },
						{ role : "other_party", givenNames : "Morgan", familyName : "Underhill" }
					] );

					var res = call( "/api/v1/enquiries/#current.id#/check", "POST", {}, clerkToken );

					expect( res.status ).toBe( 201 );
					expect( res.body.data.status ).toBe( "awaiting_decision" );
					expect( res.body.data.runBy ).toBe( "Clerk" );

					var reasons = {};

					for ( var match in res.body.data.matches ) {
						reasons[ match.partyLabel & "|" & match.reason & "|" & match.matchedName ] = match;
					}

					expect( reasons ).toHaveKey( "Rowan Thistlewood|name|Rowan Thistlewood" );
					expect( reasons[ "Rowan Thistlewood|name|Rowan Thistlewood" ].clientStatus ).toBe( "active" );
					expect( len( reasons[ "Rowan Thistlewood|name|Rowan Thistlewood" ].clientNumber ) ).toBeGT( 0 );
					expect( reasons ).toHaveKey( "Rowan Thistlewood|related|Pat Ferncastle" );
					expect( reasons ).toHaveKey( "Bobbie Unrelated|phone|Rowan Thistlewood" );
					expect( reasons ).toHaveKey( "Morgan Underhill|enquiry_party|Morgan Underhill" );
					expect( reasons[ "Morgan Underhill|enquiry_party|Morgan Underhill" ].enquiryId ).toBe( earlier.id );

					// Exactly one Rowan Thistlewood was found: this firm's.
					var rowans = res.body.data.matches.filter( ( m ) => m.matchedName == "Rowan Thistlewood" && m.partyLabel == "Rowan Thistlewood" );

					expect( rowans.len() ).toBe( 1 );
				} );

				it( "needs a decision even when nothing matches, and a new check after the parties change", function(){
					var enquiry = makeEnquiry( [ { givenNames : "Zephyrine", familyName : "Oddlybrook" } ] );

					expect( call( "/api/v1/enquiries/#enquiry.id#/accept", "POST", {}, clerkToken ).status ).toBe( 422 );

					var check = call( "/api/v1/enquiries/#enquiry.id#/check", "POST", {}, clerkToken ).body.data;

					expect( check.matchCount ).toBe( 0 );

					var refused = call( "/api/v1/enquiries/#enquiry.id#/accept", "POST", {}, clerkToken );

					expect( refused.status ).toBe( 422 );
					expect( refused.body.error.message ).toInclude( "not yet decided" );

					var decided = call( "/api/v1/conflict-checks/#check.id#/decide", "POST", { outcome : "no_conflict" }, ownerToken );

					expect( decided.status ).toBe( 200 );
					expect( decided.body.data.status ).toBe( "decided" );
					expect( decided.body.data.decisions[ 1 ].decidedBy ).toBe( "Owner" );
					expect( decided.body.data.decisions[ 1 ].reasons ).toBe( "No matches found." );

					var accepted = call( "/api/v1/enquiries/#enquiry.id#/accept", "POST", {}, clerkToken );

					expect( accepted.status ).toBe( 200 );
					expect( accepted.body.data.status ).toBe( "accepted" );

					var changed = call(
						"/api/v1/enquiries/#enquiry.id#",
						"PATCH",
						{
							version : accepted.body.data.version,
							parties : [
								{ givenNames : "Zephyrine", familyName : "Oddlybrook" },
								{ role : "other_party", givenNames : "New", familyName : "Party" }
							]
						},
						clerkToken
					);

					expect( changed.status ).toBe( 200 );
					expect( changed.body.data.status ).toBe( "open" );
					expect( changed.body.data.conflictChecks[ 1 ].status ).toBe( "superseded" );
					expect( changed.body.data.clearance.cleared ).toBeFalse();

					// A decision on the old check is no longer possible.
					expect( call( "/api/v1/conflict-checks/#check.id#/decide", "POST", { outcome : "no_conflict" }, ownerToken ).status ).toBe( 422 );
				} );

				it( "needs reasons where something matched, and consent where the decision asks for it", function(){
					contactService.create( firm.getId(), { kind : "individual", individual : { givenNames : "Casey", familyName : "Marchbank" } } );

					var enquiry = makeEnquiry( [ { givenNames : "Casey", familyName : "Marchbank" } ] );
					var check   = call( "/api/v1/enquiries/#enquiry.id#/check", "POST", {}, clerkToken ).body.data;

					expect( check.matchCount ).toBeGTE( 1 );

					var noReasons = call( "/api/v1/conflict-checks/#check.id#/decide", "POST", { outcome : "act_with_consent" }, ownerToken );

					expect( noReasons.status ).toBe( 422 );
					expect( noReasons.body.error.fieldErrors ).toHaveKey( "reasons" );

					expect(
						call(
							"/api/v1/conflict-checks/#check.id#/decide",
							"POST",
							{ outcome : "act_with_consent", reasons : "Former client in an unrelated matter." },
							ownerToken
						).status
					).toBe( 200 );

					var refused = call( "/api/v1/enquiries/#enquiry.id#/accept", "POST", {}, clerkToken );

					expect( refused.status ).toBe( 422 );
					expect( refused.body.error.message ).toInclude( "consent" );

					var consent = call(
						"/api/v1/conflict-checks/#check.id#/consent",
						"POST",
						{ givenBy : "Casey Marchbank", givenOn : dateFormat( now(), "yyyy-mm-dd" ), consentMethod : "written" },
						clerkToken
					);

					expect( consent.status ).toBe( 201, serializeJSON( consent.body ) );
					expect( consent.body.data.consents[ 1 ].recordedBy ).toBe( "Clerk" );
					expect( call( "/api/v1/enquiries/#enquiry.id#/accept", "POST", {}, clerkToken ).status ).toBe( 200 );
				} );

				it( "refuses to accept when the firm cannot act, and consent where none was asked for", function(){
					var enquiry = makeEnquiry( [ { givenNames : "Harper", familyName : "Nobodyelse" } ] );
					var check   = call( "/api/v1/enquiries/#enquiry.id#/check", "POST", {}, clerkToken ).body.data;

					call( "/api/v1/conflict-checks/#check.id#/decide", "POST", { outcome : "cannot_act", reasons : "Acting for the other side." }, ownerToken );

					expect( call( "/api/v1/enquiries/#enquiry.id#/accept", "POST", {}, clerkToken ).status ).toBe( 422 );

					var consent = call(
						"/api/v1/conflict-checks/#check.id#/consent",
						"POST",
						{ givenBy : "Harper Nobodyelse", givenOn : dateFormat( now(), "yyyy-mm-dd" ), consentMethod : "email" },
						clerkToken
					);

					expect( consent.status ).toBe( 422 );

					var fresh = call( "/api/v1/conflict-checks/#check.id#", "GET", {}, clerkToken ).body.data;

					expect( fresh.consents ).toBeEmpty();
					expect( fresh.decisions[ 1 ].outcome ).toBe( "cannot_act" );
				} );

				it( "does not let staff decide a conflict check", function(){
					var enquiry = makeEnquiry( [ { givenNames : "Remy", familyName : "Staffcheck" } ] );
					var check   = call( "/api/v1/enquiries/#enquiry.id#/check", "POST", {}, clerkToken ).body.data;

					expect( call( "/api/v1/conflict-checks/#check.id#/decide", "POST", { outcome : "no_conflict" }, clerkToken ).status ).toBe( 403 );
				} );

				it( "needs a reason to decline, and stops checks once closed", function(){
					var enquiry = makeEnquiry( [ { givenNames : "Dana", familyName : "Declinewood" } ] );

					expect( call( "/api/v1/enquiries/#enquiry.id#/decline", "POST", {}, clerkToken ).status ).toBe( 422 );

					var declined = call( "/api/v1/enquiries/#enquiry.id#/decline", "POST", { outcomeReason : "Outside our practice areas." }, clerkToken );

					expect( declined.status ).toBe( 200 );
					expect( declined.body.data.status ).toBe( "declined" );
					expect( declined.body.data.outcomeReason ).toBe( "Outside our practice areas." );
					expect( call( "/api/v1/enquiries/#enquiry.id#/check", "POST", {}, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/enquiries/#enquiry.id#/convert", "POST", {}, clerkToken ).status ).toBe( 422 );
				} );

				it( "converts once, even when asked twice at the same time", function(){
					var existing = contactService.create( firm.getId(), { kind : "individual", individual : { givenNames : "Emery", familyName : "Linkedperson" } } );
					var existingClient = clientService.create( firm.getId(), { contactId : existing.id } );

					var enquiry = makeEnquiry( [
						{ givenNames : "Jules", familyName : "Convertly", email : "jules@example.test" },
						{ kind : "organisation", organisationName : "Convertly Trading Pty Ltd" },
						{ givenNames : "Emery", familyName : "Linkedperson", contactId : existing.id },
						{ role : "other_party", givenNames : "Not", familyName : "Aclient" }
					] );

					// Not yet accepted.
					expect( call( "/api/v1/enquiries/#enquiry.id#/convert", "POST", {}, clerkToken ).status ).toBe( 422 );

					clearAndAccept( enquiry.id );

					var before  = countClients();
					var results = convertConcurrently( enquiry.id, 4 );

					expect( results.errors ).toBe( [] );
					expect( countClients() - before ).toBe( 2 );

					var after = call( "/api/v1/enquiries/#enquiry.id#", "GET", {}, clerkToken ).body.data;

					expect( after.status ).toBe( "converted" );
					expect( len( after.convertedAt ) ).toBeGT( 0 );

					for ( var party in after.parties ) {
						if ( party.role == "prospective_client" ) {
							expect( len( party.clientId ) ).toBeGT( 0 );
						} else {
							expect( party.clientId ).toBe( "" );
						}
					}

					expect( after.parties[ 3 ].clientId ).toBe( existingClient.id );

					var again = call( "/api/v1/enquiries/#enquiry.id#/convert", "POST", {}, clerkToken );

					expect( again.status ).toBe( 200 );
					expect( countClients() - before ).toBe( 2 );
					expect( again.body.data.parties[ 1 ].clientId ).toBe( after.parties[ 1 ].clientId );
				} );

				it( "links a returning client to the record found by the check, so no second one is made", function(){
					var known   = returningClient( "Robin", "Returnfield" );
					var enquiry = makeEnquiry( [ { givenNames : "Robin", familyName : "Returnfield" } ] );
					var checkId = runAndClear( enquiry.id );
					var current = call( "/api/v1/enquiries/#enquiry.id#", "GET", {}, clerkToken ).body.data;
					var linked  = linkParty( enquiry.id, current.parties[ 1 ].id, known.contactId, current.version );

					expect( linked.status ).toBe( 200, serializeJSON( linked.body ) );
					expect( linked.body.data.parties[ 1 ].contactId ).toBe( known.contactId );
					expect( linked.body.data.version ).toBe( current.version + 1 );
					// The names searched for are unchanged, so the lawyer's decision stands.
					expect( linked.body.data.clearance.cleared ).toBeTrue();
					expect( linked.body.data.clearance.checkId ).toBe( checkId );

					expect( call( "/api/v1/enquiries/#enquiry.id#/accept", "POST", {}, clerkToken ).status ).toBe( 200 );

					var before    = countClients();
					var converted = call( "/api/v1/enquiries/#enquiry.id#/convert", "POST", {}, clerkToken );

					expect( converted.status ).toBe( 200 );
					expect( converted.body.data.parties[ 1 ].clientId ).toBe( known.clientId );
					expect( countClients() ).toBe( before );

					// Once converted, the link is history.
					expect( linkParty( enquiry.id, current.parties[ 1 ].id, 0 ).status ).toBe( 422 );
				} );

				it( "links after acceptance too, and undoes a link", function(){
					var known   = returningClient( "Toni", "Undowick" );
					var enquiry = makeEnquiry( [ { givenNames : "Toni", familyName : "Undowick" } ] );

					clearAndAccept( enquiry.id );

					var linked = linkParty( enquiry.id, enquiry.parties[ 1 ].id, known.contactId );

					expect( linked.status ).toBe( 200, serializeJSON( linked.body ) );
					expect( linked.body.data.status ).toBe( "accepted" );
					expect( linked.body.data.parties[ 1 ].contactId ).toBe( known.contactId );

					var undone = linkParty( enquiry.id, enquiry.parties[ 1 ].id, 0 );

					expect( undone.status ).toBe( 200 );
					expect( undone.body.data.parties[ 1 ].contactId ).toBe( "" );
				} );

				it( "links only a prospective client, and only to a contact the check found for them", function(){
					var known     = returningClient( "Lou", "Matchington" );
					var unrelated = returningClient( "Someone", "Elsewhere" );
					var enquiry   = makeEnquiry( [
						{ givenNames : "Lou", familyName : "Matchington" },
						{ role : "other_party", givenNames : "Lou", familyName : "Matchington" },
						{ givenNames : "Lou", familyName : "Matchington" }
					] );

					// Nothing has been checked yet.
					expect( linkParty( enquiry.id, enquiry.parties[ 1 ].id, known.contactId ).status ).toBe( 422 );

					runAndClear( enquiry.id );

					expect( linkParty( enquiry.id, enquiry.parties[ 1 ].id, unrelated.contactId ).body.error.fieldErrors ).toHaveKey( "contactId" );
					expect( linkParty( enquiry.id, enquiry.parties[ 2 ].id, known.contactId ).body.error.fieldErrors ).toHaveKey( "partyId" );
					expect( linkParty( enquiry.id, 999999999, known.contactId ).body.error.fieldErrors ).toHaveKey( "partyId" );

					expect( linkParty( enquiry.id, enquiry.parties[ 1 ].id, known.contactId ).status ).toBe( 200 );
					// Two prospective clients cannot both be the same person.
					expect( linkParty( enquiry.id, enquiry.parties[ 3 ].id, known.contactId ).status ).toBe( 422 );
				} );

				it( "does not link to someone who is only related to a match", function(){
					var known   = returningClient( "Kit", "Relatedson" );
					var partner = contactService.create( firm.getId(), { kind : "individual", individual : { givenNames : "Unlike", familyName : "Zebrawood" } } );

					var related = call(
						"/api/v1/contact-relationships",
						"POST",
						{ contactId : known.contactId, relatedContactId : partner.id, relationship : "spouse" },
						ownerToken
					);
					expect( related.status ).toBe( 201, serializeJSON( related.body ) );

					var enquiry = makeEnquiry( [ { givenNames : "Kit", familyName : "Relatedson" } ] );
					var check   = call( "/api/v1/enquiries/#enquiry.id#/check", "POST", {}, clerkToken ).body.data;

					expect( check.matches.filter( ( m ) => m.contactId == partner.id && m.reason == "related" ).len() ).toBe( 1 );
					expect( linkParty( enquiry.id, enquiry.parties[ 1 ].id, partner.id ).body.error.fieldErrors ).toHaveKey( "contactId" );
				} );

				it( "refuses a link made from an out of date page, or by another firm", function(){
					var known   = returningClient( "Ash", "Stalewood" );
					var enquiry = makeEnquiry( [ { givenNames : "Ash", familyName : "Stalewood" } ] );
					var partyId = enquiry.parties[ 1 ].id;

					runAndClear( enquiry.id );

					expect( linkParty( enquiry.id, partyId, known.contactId, enquiry.version + 5 ).status ).toBe( 409 );
					expect(
						call(
							"/api/v1/enquiries/#enquiry.id#/link",
							"POST",
							{ partyId : partyId, contactId : known.contactId },
							otherOwnerToken,
							"#PREFIX#two.test"
						).status
					).toBe( 404 );
					expect( call( "/api/v1/enquiries/#enquiry.id#", "GET", {}, clerkToken ).body.data.parties[ 1 ].contactId ).toBe( "" );
				} );

				it( "records consultations against an enquiry", function(){
					var enquiry = makeEnquiry( [ { givenNames : "Quinn", familyName : "Consulted" } ] );
					var created = call(
						"/api/v1/consultations",
						"POST",
						{ enquiryId : enquiry.id, heldAt : "2026-12-01 10:30", durationMinutes : 45, notes : "First meeting." },
						clerkToken
					);

					expect( created.status ).toBe( 201 );
					expect( created.body.data.durationMinutes ).toBe( 45 );

					var updated = call(
						"/api/v1/consultations/#created.body.data.id#",
						"PATCH",
						{ version : created.body.data.version, notes : "First meeting, by video." },
						clerkToken
					);

					expect( updated.status ).toBe( 200 );
					expect( updated.body.data.notes ).toBe( "First meeting, by video." );
					expect( call( "/api/v1/enquiries/#enquiry.id#", "GET", {}, clerkToken ).body.data.consultations.len() ).toBe( 1 );
					expect( call( "/api/v1/consultations", "POST", { enquiryId : enquiry.id, heldAt : "2026-02-30 10:00" }, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/consultations/#created.body.data.id#", "DELETE", {}, clerkToken ).status ).toBe( 204 );
				} );

				it( "keeps one firm's intake away from another", function(){
					var enquiry = makeEnquiry( [ { givenNames : "Sky", familyName : "Privateperson" } ] );
					var check   = call( "/api/v1/enquiries/#enquiry.id#/check", "POST", {}, clerkToken ).body.data;
					var theirs  = contactService.create( other.getId(), { kind : "individual", individual : { familyName : "Theirs" } } );
					var host    = "#PREFIX#two.test";

					expect( call( "/api/v1/enquiries/#enquiry.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/enquiries/#enquiry.id#/check", "POST", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/enquiries/#enquiry.id#/accept", "POST", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/conflict-checks/#check.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/conflict-checks/#check.id#/decide", "POST", { outcome : "no_conflict" }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/consultations", "POST", { enquiryId : enquiry.id, heldAt : "2026-12-01 09:00" }, otherOwnerToken, host ).status ).toBe( 422 );

					var linked = call(
						"/api/v1/enquiries",
						"POST",
						{ parties : [ { familyName : "Theirs", contactId : theirs.id } ] },
						clerkToken
					);

					expect( linked.status ).toBe( 422 );
					expect( linked.body.error.fieldErrors ).toHaveKey( "parties" );
				} );

			} );

			describe( "identity", function(){

				it( "records a verification, keeping only the last four of a document number", function(){
					var person = contactService.create( firm.getId(), { kind : "individual", individual : { givenNames : "Ivy", familyName : "Verified" } } );
					var res    = call(
						"/api/v1/contact-verifications",
						"POST",
						{
							contactId  : person.id,
							verifiedOn : "2026-12-01",
							verificationMethod : "in_person",
							outcome    : "verified",
							standard   : "ARNECC VOI Standard",
							documents  : [ { documentType : "passport", issuer : "Australia", numberLast4 : "4321", expiresOn : "2030-01-31" } ]
						},
						clerkToken
					);

					expect( res.status ).toBe( 201, serializeJSON( res.body ) );
					expect( res.body.data.verifiedBy ).toBe( "Clerk" );
					expect( res.body.data.documents[ 1 ].numberLast4 ).toBe( "4321" );

					var full = call(
						"/api/v1/contact-verifications",
						"POST",
						{
							contactId  : person.id,
							verifiedOn : "2026-12-01",
							verificationMethod : "in_person",
							outcome    : "verified",
							documents  : [ { documentType : "passport", numberLast4 : "PA0004321" } ]
						},
						clerkToken
					);

					expect( full.status ).toBe( 422 );
					expect( full.body.error.fieldErrors ).toHaveKey( "documents" );

					var future = call(
						"/api/v1/contact-verifications",
						"POST",
						{ contactId : person.id, verifiedOn : "2099-01-01", verificationMethod : "video", outcome : "verified" },
						clerkToken
					);

					expect( future.status ).toBe( 422 );

					var listed = call( "/api/v1/contact-verifications?contactId=#person.id#", "GET", {}, clerkToken );

					expect( listed.body.data.len() ).toBe( 1 );
					expect( call( "/api/v1/contact-verifications/#res.body.data.id#", "GET", {}, otherOwnerToken, "#PREFIX#two.test" ).status ).toBe( 404 );
					// No edits: a verification is evidence. The route does not exist.
					expect( function(){
						call( "/api/v1/contact-verifications/#res.body.data.id#", "PATCH", {}, clerkToken );
					} ).toThrow();
				} );

				it( "records who may instruct for an organisation, once, within the firm", function(){
					var company = contactService.create( firm.getId(), { kind : "organisation", organisation : { legalName : "Authority Example Pty Ltd" } } );
					var person  = contactService.create( firm.getId(), { kind : "individual", individual : { givenNames : "Drew", familyName : "Director" } } );
					var theirs  = contactService.create( other.getId(), { kind : "individual", individual : { familyName : "Outsider" } } );
					var input   = { organisationContactId : company.id, personContactId : person.id, authorityType : "director", evidence : "ASIC company extract" };

					var created = call( "/api/v1/contact-authorities", "POST", input, clerkToken );

					expect( created.status ).toBe( 201 );
					expect( created.body.data.organisationName ).toBe( "Authority Example Pty Ltd" );
					expect( created.body.data.personName ).toBe( "Drew Director" );
					expect( call( "/api/v1/contact-authorities", "POST", input, clerkToken ).status ).toBe( 409 );

					var swapped = call(
						"/api/v1/contact-authorities",
						"POST",
						{ organisationContactId : person.id, personContactId : company.id, authorityType : "director" },
						clerkToken
					);

					expect( swapped.status ).toBe( 422 );

					var outsider = call(
						"/api/v1/contact-authorities",
						"POST",
						{ organisationContactId : company.id, personContactId : theirs.id, authorityType : "attorney" },
						clerkToken
					);

					expect( outsider.status ).toBe( 422 );
					expect( outsider.body.error.fieldErrors ).toHaveKey( "personContactId" );
					expect( call( "/api/v1/contact-authorities?contactId=#person.id#", "GET", {}, clerkToken ).body.data.len() ).toBe( 1 );
					expect( call( "/api/v1/contact-authorities/#created.body.data.id#", "DELETE", {}, otherOwnerToken, "#PREFIX#two.test" ).status ).toBe( 404 );
					expect( call( "/api/v1/contact-authorities/#created.body.data.id#", "DELETE", {}, clerkToken ).status ).toBe( 204 );
				} );

				it( "refuses a link between firms in the database too", function(){
					var mine   = contactService.create( firm.getId(), { kind : "organisation", organisation : { legalName : "Mine Pty Ltd" } } );
					var theirs = contactService.create( other.getId(), { kind : "individual", individual : { familyName : "Theirs" } } );

					expect( function(){
						queryExecute(
							"
							INSERT INTO contact_authorities ( firm_id, organisation_contact_id, person_contact_id, authority_type, created_at )
							VALUES ( :firmId, :orgId, :personId, 'director', NOW() )
							",
							{ firmId : firm.getId(), orgId : mine.id, personId : theirs.id }
						);
					} ).toThrow();
				} );

			} );

			describe( "a firm's deletion", function(){

				it( "takes its enquiries, checks and identity records with it", function(){
					var doomed  = firms.createFirm( name = "Intake Doomed", slug = PREFIX & "doomed" );
					var company = contactService.create( doomed.getId(), { kind : "organisation", organisation : { legalName : "Doomed Pty Ltd" } } );
					var person  = contactService.create( doomed.getId(), { kind : "individual", individual : { familyName : "Doomed" } } );
					var enquiry = intakeService.create( doomed.getId(), { parties : [ { familyName : "Doomed" } ] } );
					var check   = conflictService.run( doomed.getId(), enquiry.id, { id : 0, name : "Test" } );

					conflictService.decide( doomed.getId(), check.id, { outcome : "act_with_consent", reasons : "Test." }, { id : 0, name : "Test" } );
					conflictService.consent(
						doomed.getId(),
						check.id,
						{ givenBy : "Doomed", givenOn : "2026-12-01", consentMethod : "written" },
						{ id : 0, name : "Test" }
					);
					intakeService.addConsultation( doomed.getId(), { enquiryId : enquiry.id, heldAt : "2026-12-01 09:00" } );
					getInstance( "IdentityService@clients" ).createVerification(
						doomed.getId(),
						{ contactId : person.id, verifiedOn : "2026-12-01", verificationMethod : "in_person", outcome : "verified", documents : [ { documentType : "passport" } ] },
						{ id : 0, name : "Test" }
					);
					getInstance( "IdentityService@clients" ).createAuthority(
						doomed.getId(),
						{ organisationContactId : company.id, personContactId : person.id, authorityType : "director" }
					);

					queryExecute( "DELETE FROM firms WHERE id = :id", { id : doomed.getId() } );

					var left = queryExecute(
						"
						SELECT ( SELECT COUNT(*) FROM enquiries WHERE firm_id = :id )
						     + ( SELECT COUNT(*) FROM enquiry_parties WHERE firm_id = :id )
						     + ( SELECT COUNT(*) FROM consultations WHERE firm_id = :id )
						     + ( SELECT COUNT(*) FROM conflict_checks WHERE firm_id = :id )
						     + ( SELECT COUNT(*) FROM conflict_matches WHERE firm_id = :id )
						     + ( SELECT COUNT(*) FROM conflict_decisions WHERE firm_id = :id )
						     + ( SELECT COUNT(*) FROM conflict_consents WHERE firm_id = :id )
						     + ( SELECT COUNT(*) FROM contact_verifications WHERE firm_id = :id )
						     + ( SELECT COUNT(*) FROM contact_verification_documents WHERE firm_id = :id )
						     + ( SELECT COUNT(*) FROM contact_authorities WHERE firm_id = :id ) AS n
						",
						{ id : doomed.getId() }
					);

					expect( val( left.n ) ).toBe( 0 );
				} );

			} );

		} );
	}

	/* ----------------------------------------------------------- helpers */

	private struct function makeEnquiry( required array parties ){
		return call( "/api/v1/enquiries", "POST", { parties : arguments.parties }, clerkToken ).body.data;
	}

	/** Run a check and have the owner clear it. Answers the check's id. */
	private numeric function runAndClear( required numeric enquiryId ){
		var check = call( "/api/v1/enquiries/#arguments.enquiryId#/check", "POST", {}, clerkToken ).body.data;

		call( "/api/v1/conflict-checks/#check.id#/decide", "POST", { outcome : "no_conflict", reasons : "Checked." }, ownerToken );

		return check.id;
	}

	/** Run a check, have the owner clear it, and accept the enquiry. */
	private function clearAndAccept( required numeric enquiryId ){
		runAndClear( arguments.enquiryId );

		var accepted = call( "/api/v1/enquiries/#arguments.enquiryId#/accept", "POST", {}, clerkToken );

		expect( accepted.status ).toBe( 200 );
	}

	/** A person who is already a client of the firm. */
	private struct function returningClient( required string givenNames, required string familyName ){
		var person = contactService.create(
			firm.getId(),
			{ kind : "individual", individual : { givenNames : arguments.givenNames, familyName : arguments.familyName } }
		);

		return { contactId : person.id, clientId : clientService.create( firm.getId(), { contactId : person.id } ).id };
	}

	private struct function linkParty(
		required numeric enquiryId,
		required numeric partyId,
		required numeric contactId,
		numeric version = 0
	){
		var body = { partyId : arguments.partyId, contactId : arguments.contactId };

		if ( arguments.version > 0 ) {
			body[ "version" ] = arguments.version;
		}

		return call( "/api/v1/enquiries/#arguments.enquiryId#/link", "POST", body, clerkToken );
	}

	private numeric function countClients(){
		return val( queryExecute( "SELECT COUNT(*) AS n FROM clients WHERE firm_id = :id", { id : firm.getId() } ).n );
	}

	/** `threadCount` threads converting the same enquiry at once. */
	private struct function convertConcurrently( required numeric enquiryId, required numeric threadCount ){
		var names = [];

		for ( var t = 1; t <= arguments.threadCount; t++ ) {
			var threadName = "intakeConvert#t#_#replace( createUUID(), "-", "", "all" )#";

			names.append( threadName );

			thread name="#threadName#" action="run" firmId="#firm.getId()#" enquiryId="#arguments.enquiryId#" {
				thread.outcome = variables.intakeService.convert( attributes.firmId, attributes.enquiryId ).status;
			}
		}

		thread action="join" name="#names.toList()#" timeout="120000";

		var result = { statuses : [], errors : [] };

		for ( var name in names ) {
			var finished = cfthread[ name ];

			if ( structKeyExists( finished, "error" ) ) {
				result.errors.append( finished.error.message ?: "thread failed" );
			}

			if ( structKeyExists( finished, "outcome" ) ) {
				result.statuses.append( finished.outcome );
			}
		}

		return result;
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

	private function cleanup(){
		queryExecute( "DELETE FROM firms WHERE slug LIKE :p", { p : PREFIX & "%" } );
	}

}
