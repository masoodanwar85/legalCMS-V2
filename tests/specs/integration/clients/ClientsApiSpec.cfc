/**
 * Contacts and clients (plan modules A04 and A05). Contacts are individuals
 * or organisations, scoped to the host's firm; joint clients stay separate
 * contacts; a client keeps a unique number and is never deleted.
 *
 * Fixtures are invented. The ABN 18 123 456 789 and ACN 000 000 019 pass the
 * published checks and belong to no one we know of.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-clients-";

	function beforeAll(){
		super.beforeAll();
		variables.tokens         = getInstance( "ApiTokenService@core" );
		variables.firms          = getInstance( "FirmService@core" );
		variables.users          = getInstance( "UserService@core" );
		variables.roles          = getInstance( "RoleService@core" );
		variables.contactService = getInstance( "ContactService@clients" );
		cleanup();

		variables.firm  = firms.createFirm( name = "Clients One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Clients Two", slug = PREFIX & "two" );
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
		describe( "Contacts and clients", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			describe( "contacts", function(){

				it( "creates an individual with lists, and builds the names", function(){
					var res = call(
						"/api/v1/contacts",
						"POST",
						{
							kind       : "individual",
							individual : { title : "Ms", givenNames : "Jane Mary", familyName : "Citizen", dateOfBirth : "1970-03-04" },
							addresses  : [ { kind : "residential", line1 : "1 Example Street", suburb : "Exampleville", state : "NSW", postcode : "2000" } ],
							emails     : [ { email : "jane@example.test" } ],
							phones     : [ { kind : "mobile", number : "0400 000 001" } ],
							aliases    : [ "Janie Citizen" ]
						},
						clerkToken
					);

					expect( res.status ).toBe( 201 );
					expect( res.body.data.displayName ).toBe( "Jane Mary Citizen" );
					expect( res.body.data.sortName ).toBe( "Citizen, Jane Mary" );
					expect( res.body.data.individual.dateOfBirth ).toBe( "1970-03-04" );
					expect( res.body.data.addresses[ 1 ].country ).toBe( "Australia" );
					expect( res.body.data.addresses[ 1 ].isPrimary ).toBeTrue();
					expect( res.body.data.emails[ 1 ].email ).toBe( "jane@example.test" );
					expect( res.body.data.aliases ).toBe( [ "Janie Citizen" ] );
					expect( res.body.data.client ).toBeEmpty();
				} );

				it( "creates an organisation and checks its ABN and ACN", function(){
					var good = call(
						"/api/v1/contacts",
						"POST",
						{ kind : "organisation", organisation : { legalName : "Example Holdings Pty Ltd", abn : "18 123 456 789", acn : "000 000 019" } },
						ownerToken
					);

					expect( good.status ).toBe( 201 );
					expect( good.body.data.organisation.abn ).toBe( "18123456789" );
					expect( good.body.data.organisation.organisationType ).toBe( "company" );

					var bad = call(
						"/api/v1/contacts",
						"POST",
						{ kind : "organisation", organisation : { legalName : "Typo Pty Ltd", abn : "18 123 456 788" } },
						ownerToken
					);

					expect( bad.status ).toBe( 422 );
					expect( bad.body.error.fieldErrors ).toHaveKey( "abn" );
				} );

				it( "checks the ABN and ACN rules directly", function(){
					expect( contactService.isValidAbn( "18123456789" ) ).toBeTrue();
					expect( contactService.isValidAbn( "18123456780" ) ).toBeFalse();
					expect( contactService.isValidAcn( "000000019" ) ).toBeTrue();
					expect( contactService.isValidAcn( "000000018" ) ).toBeFalse();
				} );

				it( "requires a kind, and a name for an individual", function(){
					expect( call( "/api/v1/contacts", "POST", { individual : { familyName : "Nobody" } }, ownerToken ).status ).toBe( 422 );

					var res = call( "/api/v1/contacts", "POST", { kind : "individual", individual : { title : "Mr" } }, ownerToken );

					expect( res.status ).toBe( 422 );
					expect( res.body.error.fieldErrors ).toHaveKey( "familyName" );
				} );

				it( "refuses a bad email and an impossible date", function(){
					var email = call(
						"/api/v1/contacts",
						"POST",
						{ kind : "individual", individual : { familyName : "Bad" }, emails : [ { email : "not-an-email" } ] },
						ownerToken
					);
					var date = call(
						"/api/v1/contacts",
						"POST",
						{ kind : "individual", individual : { familyName : "Bad", dateOfBirth : "2001-02-30" } },
						ownerToken
					);

					expect( email.status ).toBe( 422 );
					expect( email.body.error.fieldErrors ).toHaveKey( "emails" );
					expect( date.status ).toBe( 422 );
					expect( date.body.error.fieldErrors ).toHaveKey( "dateOfBirth" );
				} );

				it( "keeps joint clients as two contacts linked as spouses", function(){
					var one = makePerson( "Alex", "Sample" );
					var two = makePerson( "Sam", "Sample" );

					expect( one.id ).notToBe( two.id );

					var link = call(
						"/api/v1/contact-relationships",
						"POST",
						{ contactId : one.id, relatedContactId : two.id, relationship : "spouse" },
						clerkToken
					);

					expect( link.status ).toBe( 201 );

					// The same relationship the other way round is a repeat for spouses.
					var again = call(
						"/api/v1/contact-relationships",
						"POST",
						{ contactId : two.id, relatedContactId : one.id, relationship : "spouse" },
						clerkToken
					);

					expect( again.status ).toBe( 409 );

					expect( call( "/api/v1/clients", "POST", { contactId : one.id }, clerkToken ).status ).toBe( 201 );
					expect( call( "/api/v1/clients", "POST", { contactId : two.id }, clerkToken ).status ).toBe( 201 );

					var fromTwo = call( "/api/v1/contact-relationships", "GET", { contactId : two.id }, clerkToken );

					expect( fromTwo.body.data.len() ).toBe( 1 );
					expect( fromTwo.body.data[ 1 ].contactName ).toBe( "Alex Sample" );
				} );

				it( "refuses a relationship to itself or to another firm's contact", function(){
					var mine   = makePerson( "Solo", "Person" );
					var theirs = call(
						"/api/v1/contacts",
						"POST",
						{ kind : "individual", individual : { familyName : "Elsewhere" } },
						otherOwnerToken,
						"#PREFIX#two.test"
					).body.data;

					var self = call(
						"/api/v1/contact-relationships",
						"POST",
						{ contactId : mine.id, relatedContactId : mine.id, relationship : "relative" },
						ownerToken
					);
					var cross = call(
						"/api/v1/contact-relationships",
						"POST",
						{ contactId : mine.id, relatedContactId : theirs.id, relationship : "relative" },
						ownerToken
					);

					expect( self.status ).toBe( 422 );
					expect( cross.status ).toBe( 422 );
					expect( cross.body.error.fieldErrors ).toHaveKey( "relatedContactId" );
				} );

				it( "refuses a link between firms in the database too", function(){
					var mine   = makePerson( "Db", "Check" );
					var theirs = call(
						"/api/v1/contacts",
						"POST",
						{ kind : "individual", individual : { familyName : "Far" } },
						otherOwnerToken,
						"#PREFIX#two.test"
					).body.data;

					expect( function(){
						queryExecute(
							"
							INSERT INTO contact_relationships ( firm_id, contact_id, related_contact_id, relationship, created_at )
							VALUES ( :firmId, :a, :b, 'relative', NOW() )
							",
							{ firmId : firm.getId(), a : mine.id, b : theirs.id }
						);
					} ).toThrow();
				} );

				it( "keeps a former name when a name changes, and finds the contact by it", function(){
					var person = makePerson( "Jo", "Before" );
					var res    = call(
						"/api/v1/contacts/#person.id#",
						"PATCH",
						{ individual : { familyName : "After" }, version : person.version },
						ownerToken
					);

					expect( res.status ).toBe( 200 );
					expect( res.body.data.displayName ).toBe( "Jo After" );
					expect( res.body.data.previousNames ).toInclude( "Jo Before" );

					var found = call( "/api/v1/contacts", "GET", { q : "Jo Before" }, clerkToken );

					expect( found.body.data.map( ( c ) => c.id ) ).toInclude( person.id );
				} );

				it( "searches by email and by phone digits, and pages", function(){
					call(
						"/api/v1/contacts",
						"POST",
						{
							kind       : "individual",
							individual : { familyName : "Findable" },
							emails     : [ { email : "findme@example.test" } ],
							phones     : [ { number : "(02) 9999 1234" } ]
						},
						ownerToken
					);

					var byEmail = call( "/api/v1/contacts", "GET", { q : "findme@" }, clerkToken );
					var byPhone = call( "/api/v1/contacts", "GET", { q : "0299991234" }, clerkToken );

					expect( byEmail.body.data.map( ( c ) => c.displayName ) ).toInclude( "Findable" );
					expect( byPhone.body.data.map( ( c ) => c.displayName ) ).toInclude( "Findable" );
					expect( byEmail.body.meta ).toHaveKey( "total" );
				} );

				it( "does not let one firm see or change another's contacts", function(){
					var mine = makePerson( "Private", "Person" );

					expect( call( "/api/v1/contacts/#mine.id#", "GET", {}, otherOwnerToken, "#PREFIX#two.test" ).status ).toBe( 404 );
					expect(
						call( "/api/v1/contacts/#mine.id#", "PATCH", { notes : "x" }, otherOwnerToken, "#PREFIX#two.test" ).status
					).toBe( 404 );
					expect( call( "/api/v1/contacts/#mine.id#", "DELETE", {}, otherOwnerToken, "#PREFIX#two.test" ).status ).toBe( 404 );

					var theirList = call( "/api/v1/contacts", "GET", { q : "Private" }, otherOwnerToken, "#PREFIX#two.test" );

					expect( theirList.body.data.map( ( c ) => c.id ) ).notToInclude( mine.id );
				} );

				it( "refuses a stale edit and a change of kind", function(){
					var person = makePerson( "Stale", "Edit" );

					expect( call( "/api/v1/contacts/#person.id#", "PATCH", { notes : "first", version : person.version }, ownerToken ).status ).toBe( 200 );

					var stale = call( "/api/v1/contacts/#person.id#", "PATCH", { notes : "second", version : person.version }, ownerToken );
					var kind  = call( "/api/v1/contacts/#person.id#", "PATCH", { kind : "organisation" }, ownerToken );

					expect( stale.status ).toBe( 409 );
					expect( stale.body.error.code ).toBe( "stale" );
					expect( kind.status ).toBe( 422 );
				} );

				it( "lets staff edit but not delete, and keeps a client's contact", function(){
					var plain  = makePerson( "Deletable", "Person" );
					var kept   = makePerson( "Kept", "Client" );
					call( "/api/v1/clients", "POST", { contactId : kept.id }, ownerToken );

					expect( call( "/api/v1/contacts/#plain.id#", "DELETE", {}, clerkToken ).status ).toBe( 403 );
					expect( call( "/api/v1/contacts/#kept.id#", "DELETE", {}, ownerToken ).status ).toBe( 409 );
					expect( call( "/api/v1/contacts/#plain.id#", "DELETE", {}, ownerToken ).status ).toBe( 204 );
				} );

			} );

			describe( "clients", function(){

				it( "numbers a new client from the firm's client sequence", function(){
					var person = makePerson( "Numbered", "Client" );
					var res    = call( "/api/v1/clients", "POST", { contactId : person.id }, ownerToken );

					expect( res.status ).toBe( 201 );
					expect( res.body.data.clientNumber ).toMatch( "^C[0-9]{5}$" );
					expect( res.body.data.status ).toBe( "active" );
					expect( res.body.data.contact.displayName ).toBe( "Numbered Client" );

					var contact = call( "/api/v1/contacts/#person.id#", "GET", {}, clerkToken );

					expect( contact.body.data.client.clientNumber ).toBe( res.body.data.clientNumber );
				} );

				it( "keeps a given number, and refuses it twice in one firm", function(){
					var first  = makePerson( "Legacy", "One" );
					var second = makePerson( "Legacy", "Two" );

					expect( call( "/api/v1/clients", "POST", { contactId : first.id, clientNumber : "OLD-1001" }, ownerToken ).body.data.clientNumber ).toBe( "OLD-1001" );

					var clash = call( "/api/v1/clients", "POST", { contactId : second.id, clientNumber : "OLD-1001" }, ownerToken );

					expect( clash.status ).toBe( 409 );
					expect( clash.body.error.fieldErrors ).toHaveKey( "clientNumber" );
				} );

				it( "makes a contact a client only once", function(){
					var person = makePerson( "Once", "Only" );

					call( "/api/v1/clients", "POST", { contactId : person.id }, ownerToken );

					var again = call( "/api/v1/clients", "POST", { contactId : person.id }, ownerToken );

					expect( again.status ).toBe( 409 );
					expect( again.body.error.fieldErrors ).toHaveKey( "contactId" );
				} );

				it( "refuses another firm's contact", function(){
					var theirs = call(
						"/api/v1/contacts",
						"POST",
						{ kind : "individual", individual : { familyName : "NotYours" } },
						otherOwnerToken,
						"#PREFIX#two.test"
					).body.data;

					var res = call( "/api/v1/clients", "POST", { contactId : theirs.id }, ownerToken );

					expect( res.status ).toBe( 422 );
					expect( res.body.error.fieldErrors ).toHaveKey( "contactId" );
				} );

				it( "marks a client former with today's date, and refuses a new number", function(){
					var person  = makePerson( "Former", "Client" );
					var created = call( "/api/v1/clients", "POST", { contactId : person.id }, ownerToken ).body.data;
					var res     = call( "/api/v1/clients/#created.id#", "PATCH", { status : "former", version : created.version }, ownerToken );

					expect( res.status ).toBe( 200 );
					expect( res.body.data.status ).toBe( "former" );
					expect( res.body.data.closedOn ).toBe( dateFormat( now(), "yyyy-mm-dd" ) );

					var renumber = call( "/api/v1/clients/#created.id#", "PATCH", { clientNumber : "NEW-1" }, ownerToken );

					expect( renumber.status ).toBe( 422 );
					// No DELETE route at all. A real request answers 405; in a test
					// request ColdBox throws instead, and which exception depends on
					// the route (here, a missing onInvalidHTTPMethod handler).
					expect( function(){
						call( "/api/v1/clients/#created.id#", "DELETE", {}, ownerToken );
					} ).toThrow();
				} );

				it( "lists clients by name or number for this firm only", function(){
					var person  = makePerson( "Listed", "Client" );
					var created = call( "/api/v1/clients", "POST", { contactId : person.id }, ownerToken ).body.data;

					var mine   = call( "/api/v1/clients", "GET", { q : "Listed" }, clerkToken );
					var theirs = call( "/api/v1/clients", "GET", { q : "Listed" }, otherOwnerToken, "#PREFIX#two.test" );

					expect( mine.body.data.map( ( c ) => c.id ) ).toInclude( created.id );
					expect( mine.body.data[ 1 ].contactName ).toBe( "Listed Client" );
					expect( theirs.body.data ).toBeEmpty();
				} );

			} );

			describe( "deleting a firm", function(){

				it( "takes its contacts and clients with it", function(){
					var doomed = firms.createFirm( name = "Clients Doomed", slug = PREFIX & "doomed" );
					var a      = contactService.create( doomed.getId(), { kind : "individual", individual : { familyName : "A" }, emails : [ { email : "a@example.test" } ] } );
					var b      = contactService.create( doomed.getId(), { kind : "individual", individual : { familyName : "B" } } );
					contactService.createRelationship( doomed.getId(), { contactId : a.id, relatedContactId : b.id, relationship : "sibling" } );
					getInstance( "ClientService@clients" ).create( doomed.getId(), { contactId : a.id } );

					queryExecute( "DELETE FROM firms WHERE id = :id", { id : doomed.getId() } );

					var left = queryExecute(
						"
						SELECT ( SELECT COUNT(*) FROM contacts WHERE firm_id = :id )
						     + ( SELECT COUNT(*) FROM contact_individuals WHERE firm_id = :id )
						     + ( SELECT COUNT(*) FROM contact_emails WHERE firm_id = :id )
						     + ( SELECT COUNT(*) FROM contact_relationships WHERE firm_id = :id )
						     + ( SELECT COUNT(*) FROM clients WHERE firm_id = :id ) AS n
						",
						{ id : doomed.getId() }
					);

					expect( val( left.n ) ).toBe( 0 );
				} );

			} );

		} );
	}

	/* ----------------------------------------------------------- helpers */

	private struct function makePerson( required string given, required string family ){
		return call(
			"/api/v1/contacts",
			"POST",
			{ kind : "individual", individual : { givenNames : arguments.given, familyName : arguments.family } },
			ownerToken
		).body.data;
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
