/**
 * Setup data (plan module A06): jurisdictions, practice areas, matter types
 * and subtypes, and number sequences. Each firm-owned list is scoped to the
 * host's firm, parents must be the same firm's, deletes are refused while
 * anything sits underneath, and concurrent numbering never repeats a number.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-setup-";

	function beforeAll(){
		super.beforeAll();
		variables.tokens       = getInstance( "ApiTokenService@core" );
		variables.firms        = getInstance( "FirmService@core" );
		variables.users        = getInstance( "UserService@core" );
		variables.roles        = getInstance( "RoleService@core" );
		variables.setupService = getInstance( "SetupService@setup" );
		cleanup();

		variables.firm  = firms.createFirm( name = "Setup One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Setup Two", slug = PREFIX & "two" );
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
		describe( "Setup data", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			describe( "jurisdictions", function(){

				it( "lists the Commonwealth, states and territories to anyone in the firm", function(){
					var res = call( "/api/v1/jurisdictions", "GET", {}, clerkToken );

					expect( res.status ).toBe( 200 );
					expect( res.body.data.map( ( j ) => j.code ) ).toInclude( "NSW" ).toInclude( "CTH" );
					expect( res.body.data.len() ).toBe( 9 );
				} );

				it( "cannot be changed through the API", function(){
					// Only GET is routed. In a test request ColdBox throws where a
					// real one answers 405.
					expect( function(){
						call( "/api/v1/jurisdictions", "POST", { code : "XX", name : "Nowhere" }, ownerToken );
					} ).toThrow( regex = "Invalid HTTP Method" );
				} );

			} );

			describe( "practice areas, matter types and subtypes", function(){

				it( "creates an area and lists it only for this firm", function(){
					var res = call( "/api/v1/practice-areas", "POST", { name : "Wills and Estates", code : "WE" }, ownerToken );

					expect( res.status ).toBe( 201 );
					expect( res.body.data.version ).toBe( 1 );
					expect( res.body.data.isActive ).toBeTrue();

					var mine   = call( "/api/v1/practice-areas", "GET", {}, clerkToken );
					var theirs = call( "/api/v1/practice-areas", "GET", {}, otherOwnerToken, "#PREFIX#two.test" );

					expect( mine.body.data.map( ( a ) => a.name ) ).toInclude( "Wills and Estates" );
					expect( theirs.body.data.map( ( a ) => a.name ) ).notToInclude( "Wills and Estates" );
				} );

				it( "lets staff view but not change", function(){
					var res = call( "/api/v1/practice-areas", "POST", { name : "Clerk's area" }, clerkToken );

					expect( res.status ).toBe( 403 );
				} );

				it( "requires a name, naming the field", function(){
					var res = call( "/api/v1/practice-areas", "POST", { code : "NN" }, ownerToken );

					expect( res.status ).toBe( 422 );
					expect( res.body.error.fieldErrors ).toHaveKey( "name" );
				} );

				it( "requires a matter type's practice area", function(){
					var res = call( "/api/v1/matter-types", "POST", { name : "Orphan" }, ownerToken );

					expect( res.status ).toBe( 422 );
					expect( res.body.error.fieldErrors ).toHaveKey( "practiceAreaId" );
				} );

				it( "refuses another firm's practice area as the parent", function(){
					var theirs = call( "/api/v1/practice-areas", "POST", { name : "Their area" }, otherOwnerToken, "#PREFIX#two.test" );
					var res    = call(
						"/api/v1/matter-types",
						"POST",
						{ name : "Sneaky", practiceAreaId : theirs.body.data.id },
						ownerToken
					);

					expect( res.status ).toBe( 422 );
					expect( res.body.error.fieldErrors ).toHaveKey( "practiceAreaId" );
				} );

				it( "refuses a link between firms in the database too", function(){
					var theirs = call( "/api/v1/practice-areas", "POST", { name : "Their DB area" }, otherOwnerToken, "#PREFIX#two.test" );

					expect( function(){
						queryExecute(
							"
							INSERT INTO matter_types ( firm_id, practice_area_id, name, created_at, updated_at )
							VALUES ( :firmId, :areaId, 'Cross-firm', NOW(), NOW() )
							",
							{ firmId : firm.getId(), areaId : theirs.body.data.id }
						);
					} ).toThrow();
				} );

				it( "refuses a new type under an inactive area", function(){
					var area = call( "/api/v1/practice-areas", "POST", { name : "Retired area", isActive : false }, ownerToken );
					var res  = call( "/api/v1/matter-types", "POST", { name : "Late", practiceAreaId : area.body.data.id }, ownerToken );

					expect( res.status ).toBe( 422 );
					expect( res.body.error.fieldErrors ).toHaveKey( "practiceAreaId" );
				} );

				it( "allows a type name once per area, and again in another area", function(){
					var first  = call( "/api/v1/practice-areas", "POST", { name : "Litigation" }, ownerToken ).body.data;
					var second = call( "/api/v1/practice-areas", "POST", { name : "Family" }, ownerToken ).body.data;

					expect( call( "/api/v1/matter-types", "POST", { name : "Appeal", practiceAreaId : first.id }, ownerToken ).status ).toBe( 201 );

					var again = call( "/api/v1/matter-types", "POST", { name : "Appeal", practiceAreaId : first.id }, ownerToken );

					expect( again.status ).toBe( 409 );
					expect( again.body.error.fieldErrors ).toHaveKey( "name" );
					expect( call( "/api/v1/matter-types", "POST", { name : "Appeal", practiceAreaId : second.id }, ownerToken ).status ).toBe( 201 );
				} );

				it( "lists one area's types when asked", function(){
					var area  = call( "/api/v1/practice-areas", "POST", { name : "Property" }, ownerToken ).body.data;
					var other = call( "/api/v1/practice-areas", "POST", { name : "Commercial" }, ownerToken ).body.data;
					call( "/api/v1/matter-types", "POST", { name : "Purchase", practiceAreaId : area.id }, ownerToken );
					call( "/api/v1/matter-types", "POST", { name : "Shareholder agreement", practiceAreaId : other.id }, ownerToken );

					var res = call( "/api/v1/matter-types", "GET", { practiceAreaId : area.id }, clerkToken );

					expect( res.status ).toBe( 200 );
					expect( res.body.data.map( ( t ) => t.name ) ).toBe( [ "Purchase" ] );
					expect( call( "/api/v1/matter-types", "GET", { practiceAreaId : "x" }, clerkToken ).status ).toBe( 422 );
				} );

				it( "refuses to delete an area that has types, and deletes it once empty", function(){
					var area    = call( "/api/v1/practice-areas", "POST", { name : "Estates" }, ownerToken ).body.data;
					var type    = call( "/api/v1/matter-types", "POST", { name : "Probate", practiceAreaId : area.id }, ownerToken ).body.data;
					var subtype = call( "/api/v1/matter-subtypes", "POST", { name : "With will", matterTypeId : type.id }, ownerToken );

					expect( subtype.status ).toBe( 201 );
					expect( call( "/api/v1/practice-areas/#area.id#", "DELETE", {}, ownerToken ).status ).toBe( 409 );
					expect( call( "/api/v1/matter-types/#type.id#", "DELETE", {}, ownerToken ).status ).toBe( 409 );
					expect( call( "/api/v1/matter-subtypes/#subtype.body.data.id#", "DELETE", {}, ownerToken ).status ).toBe( 204 );
					expect( call( "/api/v1/matter-types/#type.id#", "DELETE", {}, ownerToken ).status ).toBe( 204 );
					expect( call( "/api/v1/practice-areas/#area.id#", "DELETE", {}, ownerToken ).status ).toBe( 204 );
				} );

				it( "answers 404 for another firm's record", function(){
					var mine = call( "/api/v1/practice-areas", "POST", { name : "Mine only" }, ownerToken ).body.data;

					expect( call( "/api/v1/practice-areas/#mine.id#", "GET", {}, otherOwnerToken, "#PREFIX#two.test" ).status ).toBe( 404 );
					expect(
						call( "/api/v1/practice-areas/#mine.id#", "PATCH", { name : "Taken" }, otherOwnerToken, "#PREFIX#two.test" ).status
					).toBe( 404 );
					expect( call( "/api/v1/practice-areas/#mine.id#", "DELETE", {}, otherOwnerToken, "#PREFIX#two.test" ).status ).toBe( 404 );
				} );

				it( "refuses a stale edit", function(){
					var area = call( "/api/v1/practice-areas", "POST", { name : "Employment" }, ownerToken ).body.data;

					expect( call( "/api/v1/practice-areas/#area.id#", "PATCH", { name : "Employment law", version : 1 }, ownerToken ).status ).toBe( 200 );

					var res = call( "/api/v1/practice-areas/#area.id#", "PATCH", { name : "Workplace", version : 1 }, ownerToken );

					expect( res.status ).toBe( 409 );
					expect( res.body.error.code ).toBe( "stale" );
				} );

			} );

			describe( "number sequences", function(){

				it( "gives every firm matter, client, invoice and credit note sequences", function(){
					var res = call( "/api/v1/number-sequences", "GET", {}, clerkToken );

					expect( res.status ).toBe( 200 );
					expect( res.body.data.map( ( s ) => s.key ) ).toBe( [ "client", "credit_note", "invoice", "matter" ] );
				} );

				it( "formats numbers with the prefix and padding", function(){
					expect( setupService.format( "M", 5, 42 ) ).toBe( "M00042" );
					expect( setupService.format( "", 3, 123456 ) ).toBe( "123456" );
				} );

				it( "issues numbers in order, after the admin's next value", function(){
					var matter = sequenceFor( "matter", ownerToken );
					var res    = call(
						"/api/v1/number-sequences/#matter.id#",
						"PATCH",
						{ prefix : "WE-", padding : 4, nextValue : 100, version : matter.version },
						ownerToken
					);

					expect( res.status ).toBe( 200 );
					expect( setupService.nextNumber( firm.getId(), "matter" ) ).toBe( "WE-0100" );
					expect( setupService.nextNumber( firm.getId(), "matter" ) ).toBe( "WE-0101" );
				} );

				it( "refuses to move the next value backwards", function(){
					// Issue one first, so the counter is past 1 whatever ran before.
					setupService.nextNumber( firm.getId(), "matter" );

					var matter = sequenceFor( "matter", ownerToken );
					var res    = call(
						"/api/v1/number-sequences/#matter.id#",
						"PATCH",
						{ nextValue : 1, version : matter.version },
						ownerToken
					);

					expect( res.status ).toBe( 422 );
					expect( res.body.error.fieldErrors ).toHaveKey( "nextValue" );
				} );

				it( "refuses an edit made before a number was issued", function(){
					var client = sequenceFor( "client", ownerToken );

					setupService.nextNumber( firm.getId(), "client" );

					var res = call(
						"/api/v1/number-sequences/#client.id#",
						"PATCH",
						{ prefix : "CL", version : client.version },
						ownerToken
					);

					expect( res.status ).toBe( 409 );
					expect( res.body.error.code ).toBe( "stale" );
				} );

				it( "lets staff view but not change", function(){
					var client = sequenceFor( "client", clerkToken );

					expect( call( "/api/v1/number-sequences/#client.id#", "PATCH", { prefix : "X" }, clerkToken ).status ).toBe( 403 );
				} );

				it( "never gives two concurrent requests the same number", function(){
					// The other firm has never used its sequences, so the first
					// allocations also race to create the rows.
					var issued = allocateConcurrently( other.getId(), 8, 5 );

					expect( issued.errors ).toBe( [] );
					expect( issued.numbers.len() ).toBe( 40 );

					var distinct = {};
					for ( var number in issued.numbers ) {
						distinct[ number ] = true;
					}

					expect( structCount( distinct ) ).toBe( 40 );
					expect( distinct ).toHaveKey( "M00001" ).toHaveKey( "M00040" );
				} );

			} );

			describe( "deleting a firm", function(){

				it( "takes its setup data with it", function(){
					var doomed = firms.createFirm( name = "Setup Doomed", slug = PREFIX & "doomed" );
					var area   = setupService.create( "practiceArea", doomed.getId(), { name : "Area" } );
					var type   = setupService.create( "matterType", doomed.getId(), { name : "Type", practiceAreaId : area.id } );
					setupService.create( "matterSubtype", doomed.getId(), { name : "Sub", matterTypeId : type.id } );
					setupService.nextNumber( doomed.getId(), "matter" );

					queryExecute( "DELETE FROM firms WHERE id = :id", { id : doomed.getId() } );

					var left = queryExecute(
						"
						SELECT ( SELECT COUNT(*) FROM practice_areas WHERE firm_id = :id )
						     + ( SELECT COUNT(*) FROM matter_types WHERE firm_id = :id )
						     + ( SELECT COUNT(*) FROM matter_subtypes WHERE firm_id = :id )
						     + ( SELECT COUNT(*) FROM number_sequences WHERE firm_id = :id ) AS n
						",
						{ id : doomed.getId() }
					);

					expect( val( left.n ) ).toBe( 0 );
				} );

			} );

		} );
	}

	/* ----------------------------------------------------------- helpers */

	private struct function sequenceFor( required string key, required string token ){
		var res = call( "/api/v1/number-sequences", "GET", {}, arguments.token );

		for ( var sequence in res.body.data ) {
			if ( sequence.key == arguments.key ) {
				return sequence;
			}
		}

		return {};
	}

	/**
	 * `threadCount` threads, each taking `each` numbers at once.
	 *
	 * @return { numbers : every number issued, errors : any thread's failure }
	 */
	private struct function allocateConcurrently( required numeric firmId, required numeric threadCount, required numeric each ){
		var names = [];

		for ( var t = 1; t <= arguments.threadCount; t++ ) {
			var threadName = "setupSeq#t#_#replace( createUUID(), "-", "", "all" )#";

			names.append( threadName );

			thread name="#threadName#" action="run" firmId="#arguments.firmId#" each="#arguments.each#" {
				thread.numbers = [];
				for ( n = 1; n <= attributes.each; n++ ) {
					thread.numbers.append( variables.setupService.nextNumber( attributes.firmId, "matter" ) );
				}
			}
		}

		thread action="join" name="#names.toList()#" timeout="120000";

		var result = { numbers : [], errors : [] };

		for ( var name in names ) {
			var finished = cfthread[ name ];

			if ( structKeyExists( finished, "error" ) ) {
				result.errors.append( finished.error.message ?: "thread failed" );
			}

			if ( structKeyExists( finished, "numbers" ) ) {
				result.numbers.append( finished.numbers, true );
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
