/**
 * Retention periods and legal holds (plan module D04): a closed file is kept
 * for the period the firm set, a hold outranks any period, and while a matter
 * is held its court records and events cannot be removed.
 *
 * Periods and names are invented. No period here is a legal requirement.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-records-";

	function beforeAll(){
		super.beforeAll();
		variables.tokens          = getInstance( "ApiTokenService@core" );
		variables.firms           = getInstance( "FirmService@core" );
		variables.users           = getInstance( "UserService@core" );
		variables.roles           = getInstance( "RoleService@core" );
		variables.intakeService   = getInstance( "IntakeService@clients" );
		variables.conflictService = getInstance( "ConflictService@clients" );
		cleanup();

		variables.firm  = firms.createFirm( name = "Records One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Records Two", slug = PREFIX & "two" );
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
		describe( "Retention and legal holds", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			describe( "retention periods", function(){

				it( "keeps a closed file for its type's period, else the firm's, and lists it once that has passed", function(){
					var typeId = matterType( "Example wills" );
					var typed  = closed( openMatter( "Tia Typed", "Typed" ), "2020-02-29", typeId );
					var plain  = closed( openMatter( "Pat Plain", "Plain" ), "2020-02-29" );
					var active = openMatter( "Ona Open", "Open" );

					expect( recordOf( plain ).state ).toBe( "no_period" );
					expect( recordOf( plain ).keepUntil ).toBe( "" );
					expect( recordOf( active ).state ).toBe( "open" );

					var rest = call( "/api/v1/retention-rules", "POST", { years : 3, source : "Example firm policy" }, ownerToken );
					var own  = call( "/api/v1/retention-rules", "POST", { matterTypeId : typeId, permanent : true, source : "Example policy for wills" }, ownerToken );

					expect( rest.status ).toBe( 201, serializeJSON( rest.body ) );
					expect( own.status ).toBe( 201, serializeJSON( own.body ) );

					var past = recordOf( plain );

					expect( past.state ).toBe( "ended" );
					expect( past.keepUntil ).toBe( "2023-02-28" );
					expect( past.source ).toBe( "Example firm policy" );
					expect( recordOf( typed ).state ).toBe( "permanent" );
					expect( listed( "ended" ) ).toInclude( plain.id );
					expect( listed( "ended" ) ).notToInclude( typed.id );
					expect( listed( "" ) ).notToInclude( active.id );

					// Deleting the type would leave its files to the shorter period.
					expect( call( "/api/v1/matter-types/#typeId#", "DELETE", {}, ownerToken ).status ).toBe( 409 );

					// A longer period moves files already closed.
					var longer = call( "/api/v1/retention-rules/#rest.body.data.id#", "PATCH", { years : 100, source : "Example", version : rest.body.data.version }, ownerToken );

					expect( longer.status ).toBe( 200, serializeJSON( longer.body ) );
					expect( recordOf( plain ).state ).toBe( "keeping" );
					expect( listed( "ended" ) ).notToInclude( plain.id );
				} );

				it( "still keeps a file on the last day of its period", function(){
					var matter = openMatter( "Lou Last", "Last day" );
					var today  = getInstance( "MatterClock@matters" ).today();
					var rule   = call( "/api/v1/retention-rules", "GET", {}, ownerToken ).body.data.filter( ( r ) => r.matterTypeId == "" )[ 1 ];

					expect( call( "/api/v1/retention-rules/#rule.id#", "PATCH", { years : 2, source : "Example" }, ownerToken ).status ).toBe( 200 );
					closed( matter, dateFormat( dateAdd( "yyyy", -2, today ), "yyyy-mm-dd" ) );
					expect( recordOf( matter ).keepUntil ).toBe( today );
					expect( recordOf( matter ).state ).toBe( "keeping" );
					closed( matter, dateFormat( dateAdd( "d", -1, dateAdd( "yyyy", -2, today ) ), "yyyy-mm-dd" ) );
					expect( recordOf( matter ).state ).toBe( "ended" );
				} );

				it( "refuses an unclear period, a missing source, a second rule for the same files, and staff", function(){
					var uri = "/api/v1/retention-rules";

					expect( call( uri, "POST", { source : "Blank" }, ownerToken ).body.error.fieldErrors ).toHaveKey( "years" );
					expect( call( uri, "POST", { years : 7, permanent : true, source : "Both" }, ownerToken ).status ).toBe( 422 );
					expect( call( uri, "POST", { years : 0, source : "None" }, ownerToken ).status ).toBe( 422 );
					expect( call( uri, "POST", { years : 1.5, source : "Part" }, ownerToken ).status ).toBe( 422 );
					expect( call( uri, "POST", { years : 7 }, ownerToken ).status ).toBe( 422 );
					expect( call( uri, "POST", { years : 7, source : "Again" }, ownerToken ).status ).toBe( 409 );
					expect( call( uri, "POST", { years : 7, source : "Staff" }, clerkToken ).status ).toBe( 403 );
					expect( call( "/api/v1/matter-records?state=nonsense", "GET", {}, ownerToken ).status ).toBe( 422 );
				} );

			} );

			describe( "legal holds", function(){

				it( "keeps a matter held until the last hold is released, whatever its period", function(){
					var matter = closed( openMatter( "Hana Hold", "Held" ), "2000-01-01" );
					var first  = call( "/api/v1/legal-holds", "POST", { matterId : matter.id, reason : "Claim expected" }, clerkToken );
					var second = call( "/api/v1/legal-holds", "POST", { matterId : matter.id, reason : "Regulator asked" }, clerkToken );

					expect( first.status ).toBe( 201, serializeJSON( first.body ) );
					expect( recordOf( matter ).state ).toBe( "held" );
					expect( listed( "ended" ) ).notToInclude( matter.id );

					var uri = "/api/v1/legal-holds/#first.body.data.id#/release";

					expect( call( uri, "POST", { reason : "Over", version : 1 }, clerkToken ).status ).toBe( 403 );
					expect( call( uri, "POST", { version : 1 }, ownerToken ).status ).toBe( 422 );
					expect( call( uri, "POST", { reason : "Over", version : 1 }, ownerToken ).status ).toBe( 200 );
					expect( call( uri, "POST", { reason : "Twice", version : 2 }, ownerToken ).status ).toBe( 422 );
					expect( recordOf( matter ).state ).toBe( "held" );

					expect( call( "/api/v1/legal-holds/#second.body.data.id#/release", "POST", { reason : "Done", version : 1 }, ownerToken ).status ).toBe( 200 );

					var after = recordOf( matter );

					expect( after.state ).toBe( "ended" );
					expect( after.holds.len() ).toBe( 2 );
					expect( after.holds[ 2 ].releaseReason ).toBe( "Over" );
				} );

				it( "stops court records and events being removed, until it is released", function(){
					var matter     = openMatter( "Cora Court", "Court" );
					var other      = openMatter( "Olly Other", "Shares the proceeding" );
					var proceeding = made( "proceedings", { matterId : matter.id, title : "Court v Example", courtName : "Example Court" } );

					made( "matter-proceedings", { proceedingId : proceeding.id, matterId : other.id } );

					var order      = made( "court-orders", { proceedingId : proceeding.id, madeOn : "2026-01-05", summary : "File evidence" } );
					var obligation = made( "court-order-obligations", { courtOrderId : order.id, description : "File", pageReference : "p 1" } );
					var filing     = made( "document-filings", { proceedingId : proceeding.id, documentTitle : "Claim" } );
					var service    = made( "document-services", { proceedingId : proceeding.id, documentTitle : "Claim", serviceMethod : "post", servedOn : "2026-01-06", servedOnName : "Example Pty Ltd" } );
					var meeting    = made( "calendar-events", { matterId : matter.id, title : "Meeting", startsOn : "2026-01-07" } );
					var lawyer     = made( "contacts", { kind : "individual", individual : { familyName : "Example lawyer" } } );
					var party      = call( "/api/v1/proceeding-participants", "POST", { proceedingId : proceeding.id, contactId : matter.clients[ 1 ].contactId, role : "applicant", representedById : lawyer.id }, ownerToken );

					expect( party.status ).toBe( 201, serializeJSON( party.body ) );

					var uris       = [
						"proceeding-participants/#party.body.data.participants[ 1 ].id#",
						"court-order-obligations/#obligation.id#",
						"court-orders/#order.id#",
						"document-services/#service.id#",
						"document-filings/#filing.id#"
					];

					// Held through the second matter of the proceeding.
					var hold = made( "legal-holds", { matterId : other.id, reason : "Claim expected" } );

					for ( var uri in uris ) {
						expect( call( "/api/v1/" & uri, "DELETE", {}, ownerToken ).status ).toBe( 409, uri );
						expect( call( "/api/v1/" & uri, "DELETE", {}, otherOwnerToken, "#PREFIX#two.test" ).status ).toBe( 404, uri );
					}

					expect( call( "/api/v1/contacts/#lawyer.id#", "DELETE", {}, ownerToken ).status ).toBe( 409 );

					made( "legal-holds", { matterId : matter.id, reason : "Also this one" } );
					expect( call( "/api/v1/calendar-events/#meeting.id#", "DELETE", {}, ownerToken ).status ).toBe( 409 );

					expect( call( "/api/v1/calendar-events/#meeting.id#", "PATCH", { matterId : "", version : meeting.version }, ownerToken ).status ).toBe( 409 );

					for ( var held in [ matter, other ] ) {
						var active = recordOf( held ).holds[ 1 ];

						expect( call( "/api/v1/legal-holds/#active.id#/release", "POST", { reason : "Over", version : active.version }, ownerToken ).status ).toBe( 200 );
					}

					for ( var uri in uris ) {
						expect( call( "/api/v1/" & uri, "DELETE", {}, ownerToken ).status ).toBe( 204, uri );
					}

					expect( call( "/api/v1/contacts/#lawyer.id#", "DELETE", {}, ownerToken ).status ).toBe( 204 );

					expect( call( "/api/v1/calendar-events/#meeting.id#", "DELETE", {}, ownerToken ).status ).toBe( 204 );
				} );

				it( "shows nothing to another firm, someone walled out, or someone without permission", function(){
					var matter = openMatter( "Wes Walled", "Walled" );
					var hold   = made( "legal-holds", { matterId : matter.id, reason : "Private reason" } );
					var rule   = call( "/api/v1/retention-rules", "GET", {}, ownerToken ).body.data[ 1 ];
					var theirs = "#PREFIX#two.test";

					expect( call( "/api/v1/matter-records/#matter.id#", "GET", {}, otherOwnerToken, theirs ).status ).toBe( 404 );
					expect( call( "/api/v1/matter-records", "GET", {}, otherOwnerToken, theirs ).body.data ).toBeEmpty();
					expect( call( "/api/v1/legal-holds", "POST", { matterId : matter.id, reason : "X" }, otherOwnerToken, theirs ).status ).toBe( 404 );
					expect( call( "/api/v1/legal-holds/#hold.id#/release", "POST", { reason : "X", version : 1 }, otherOwnerToken, theirs ).status ).toBe( 404 );
					expect( call( "/api/v1/retention-rules", "GET", {}, otherOwnerToken, theirs ).body.data ).toBeEmpty();
					expect( call( "/api/v1/retention-rules/#rule.id#", "PATCH", { years : 1, source : "X" }, otherOwnerToken, theirs ).status ).toBe( 404 );
					expect( call( "/api/v1/retention-rules/#rule.id#", "DELETE", {}, otherOwnerToken, theirs ).status ).toBe( 404 );
					expect( call( "/api/v1/retention-rules", "POST", { matterTypeId : matterType( "Example conveyancing" ), years : 1, source : "X" }, otherOwnerToken, theirs ).status ).toBe( 422 );

					expect( call( "/api/v1/matter-access", "POST", { matterId : matter.id, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBeLT( 300 );
					expect( call( "/api/v1/matter-records/#matter.id#", "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( listed( "held", clerkToken ) ).notToInclude( matter.id );
					expect( call( "/api/v1/legal-holds", "POST", { matterId : matter.id, reason : "X" }, clerkToken ).status ).toBe( 404 );
					expect( listed( "held" ) ).toInclude( matter.id );

					// Someone who may release holds, but not see this matter.
					expect( call( "/api/v1/matter-access", "POST", { matterId : matter.id, userId : partner.getId(), access : "deny" }, ownerToken ).status ).toBeLT( 300 );
					expect( call( "/api/v1/legal-holds/#hold.id#/release", "POST", { reason : "X", version : 1 }, partnerToken ).status ).toBe( 404 );
					expect( call( "/api/v1/matter-records", "GET", {}, nobodyToken ).status ).toBe( 403 );
					expect( recordOf( matter ).holds[ 1 ].releasedAt ).toBe( "" );
				} );

			} );

		} );
	}

	/** Something created by the owner. */
	private struct function made( required string path, required struct input ){
		var res = call( "/api/v1/" & arguments.path, "POST", arguments.input, ownerToken );

		expect( res.status ).toBe( 201, arguments.path & serializeJSON( res.body ) );

		return res.body.data;
	}

	private struct function recordOf( required struct matter ){
		var res = call( "/api/v1/matter-records/#arguments.matter.id#", "GET", {}, ownerToken );

		expect( res.status ).toBe( 200, serializeJSON( res.body ) );

		return res.body.data;
	}

	private array function listed( required string state, string token = ownerToken ){
		var res = call( "/api/v1/matter-records", "GET", { state : arguments.state, perPage : 100 }, arguments.token );

		expect( res.status ).toBe( 200, serializeJSON( res.body ) );

		return res.body.data.map( ( r ) => r.matterId );
	}

	/** Closed on a past day, which the API rightly does not allow. */
	private struct function closed( required struct matter, required string closedOn, numeric typeId = 0 ){
		queryExecute(
			"UPDATE matters SET status = 'closed', closed_on = :closedOn, matter_type_id = NULLIF( :typeId, 0 ) WHERE id = :id",
			{ closedOn : arguments.closedOn, typeId : arguments.typeId, id : arguments.matter.id }
		);

		return arguments.matter;
	}

	private numeric function matterType( required string name ){
		var area = made( "practice-areas", { name : arguments.name, code : left( hash( arguments.name ), 6 ) } );

		return made( "matter-types", { practiceAreaId : area.id, name : arguments.name, code : left( hash( arguments.name ), 6 ) } ).id;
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

		queryExecute( "DELETE FROM proceedings WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "DELETE FROM matters WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "DELETE FROM firms WHERE slug LIKE :p", { p : PREFIX & "%" } );
	}

}
