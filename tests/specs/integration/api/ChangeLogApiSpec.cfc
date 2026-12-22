/**
 * Reading the change log: who may, narrowing it, and what an ethical wall
 * keeps out of it. The log holds copies of records, so it must hide whatever
 * the records themselves would.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-clogapi-";
	variables.HOST   = "zzt-clogapi-one.test";
	variables.OTHER  = "zzt-clogapi-two.test";

	function beforeAll(){
		super.beforeAll();
		variables.tokens    = getInstance( "ApiTokenService@core" );
		variables.firms     = getInstance( "FirmService@core" );
		variables.users     = getInstance( "UserService@core" );
		variables.roles     = getInstance( "RoleService@core" );
		variables.changeLog = getInstance( "ChangeLogService@core" );
		cleanup();

		variables.here  = newFirm( "one", HOST );
		variables.there = newFirm( "two", OTHER );
	}

	function afterAll(){
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "GET /change-log", function(){

			beforeEach( function( currentSpec ){
				setup();
				queryExecute( "DELETE FROM api_change_log WHERE firm_id IN ( SELECT id FROM firms WHERE slug LIKE :p )", { p : PREFIX & "%" } );
			} );

			it( "says who changed what, newest first, and one entry says what it said before", function(){
				var made = call( "/api/v1/offices", "POST", { name : "City", isActive : true }, here.owner.token );
				expect( made.status ).toBe( 201, serializeJSON( made.body ) );
				var edited = call( "/api/v1/offices/#made.body.data.id#", "PATCH", { id : made.body.data.id, name : "Harbour", version : made.body.data.version }, here.owner.token );
				expect( edited.status ).toBe( 200, serializeJSON( edited.body ) );

				var res = call( "/api/v1/change-log", "GET", {}, here.owner.token );

				expect( res.status ).toBe( 200, serializeJSON( res.body ) );
				expect( res.body.meta.total ).toBe( 2 );

				var latest = res.body.data[ 1 ];

				expect( latest.action ).toBe( "update" );
				expect( latest.resourceType ).toBe( "office" );
				expect( latest.title ).toBe( "Harbour" );
				expect( latest.userName ).toBe( "owner" );
				expect( latest.changedFields ).toInclude( "name" );
				expect( latest ).notToHaveKey( "before" );

				var one = call( "/api/v1/change-log/#latest.id#", "GET", { id : latest.id }, here.owner.token );

				expect( one.body.data.before.name ).toBe( "City" );
				expect( one.body.data.after.name ).toBe( "Harbour" );
			} );

			it( "is the owner's alone, unless a role is given the permission", function(){
				var id = entry( "user", 1, { "name" : "A" } );

				for ( var address in [ "change-log", "change-log/#id#", "change-log-choices" ] ) {
					expect( call( "/api/v1/" & address, "GET", {}, here.staff.token ).status ).toBe( 403, address );
				}

				expect( call( "/api/v1/change-log", "GET", {}, "" ).status ).toBe( 401 );
			} );

			it( "never shows another firm's changes", function(){
				var theirs = entry( type = "user", id = 1, after = { "name" : "Theirs" }, at = there );

				expect( titles() ).toBe( [] );
				expect( call( "/api/v1/change-log/#theirs#", "GET", { id : theirs }, here.owner.token ).status ).toBe( 404 );
				// Naming their user does not reach across either.
				expect( titles( { userId : there.owner.id } ) ).toBe( [] );
				expect( call( "/api/v1/change-log-choices", "GET", {}, here.owner.token ).body.data.types ).toBe( [] );
				expect( titles( {}, there.owner.token, OTHER ) ).toBe( [ "Theirs" ] );
			} );

			it( "narrows by person, kind, record and action", function(){
				entry( "office", 5, { "name" : "Office five" } );
				entry( "office", 6, { "name" : "Office six" } );
				entry( type = "role", id = 5, after = { "name" : "Role five" }, action = "delete", by = here.staff.id );

				expect( titles( { resourceType : "office" } ) ).toBe( [ "Office six", "Office five" ] );
				expect( titles( { resourceType : "office", resourceId : 5 } ) ).toBe( [ "Office five" ] );
				expect( titles( { userId : here.staff.id } ) ).toBe( [ "Role five" ] );
				expect( titles( { action : "delete" } ) ).toBe( [ "Role five" ] );

				var choices = call( "/api/v1/change-log-choices", "GET", {}, here.owner.token ).body.data;

				expect( choices.types ).toBe( [ "office", "role" ] );
				expect( choices.people.map( ( p ) => p.name ) ).toBe( [ "owner", "staff" ] );
				expect( choices.limited ).toBeFalse();
			} );

			it( "takes days as the firm's own days", function(){
				// 10:30 pm on the 9th and half past midnight on the 10th, in Sydney (UTC+11 in December).
				moment( entry( "office", 1, { "name" : "Late on the 9th" } ), "2026-12-09 11:30:00" );
				moment( entry( "office", 2, { "name" : "Early on the 10th" } ), "2026-12-09 13:30:00" );
				moment( entry( "office", 3, { "name" : "Early on the 11th" } ), "2026-12-10 13:00:00" );

				expect( titles( { from : "2026-12-10", to : "2026-12-10" } ) ).toBe( [ "Early on the 10th" ] );
				expect( titles( { to : "2026-12-09" } ) ).toBe( [ "Late on the 9th" ] );
			} );

			it( "refuses a filter it cannot read", function(){
				for ( var bad in [ { from : "1/2/26" }, { from : "2026-02-30" }, { from : "2026-03-02", to : "2026-03-01" }, { userId : "x" }, { resourceType : "a' OR 1=1" } ] ) {
					expect( call( "/api/v1/change-log", "GET", bad, here.owner.token ).status ).toBe( 422, serializeJSON( bad ) );
				}
			} );

			describe( "past an ethical wall", function(){

				beforeEach( function( currentSpec ){
					variables.walled = newMatter( "ZZT-WALLED-1", "Hush project" );
					variables.plain  = newMatter( "ZZT-PLAIN-1", "Ordinary sale" );
					deny( walled, here.second.id );

					entry( "office", 1, { "name" : "Open: an office" } );
					entry( "matter", walled, { "title" : "Hush project" } );
					entry( "matter", plain, { "title" : "Ordinary sale" } );
					entry( "task", 1, { "title" : "Hidden task", "matterId" : walled } );
					entry( "task", 2, { "title" : "Plain task", "matterId" : plain } );
				} );

				it( "someone the wall does not stop sees everything", function(){
					expect( titles( {}, here.owner.token ).len() ).toBe( 5 );
				} );

				it( "leaves out the matter and everything on it, for the person walled off", function(){
					expect( titles( {}, here.second.token ) ).toBe( [ "Plain task", "Ordinary sale", "Open: an office" ] );
					expect( call( "/api/v1/change-log-choices", "GET", {}, here.second.token ).body.data.limited ).toBeTrue();
				} );

				it( "answers 404 for an entry it left out", function(){
					var hidden = titlesAndIds( here.owner.token ).filter( ( row ) => row.title == "Hidden task" )[ 1 ].id;

					expect( call( "/api/v1/change-log/#hidden#", "GET", { id : hidden }, here.second.token ).status ).toBe( 404 );
				} );

				it( "leaves out an entry that moved a record off the hidden matter", function(){
					entry( type = "task", id = 3, before = { "title" : "Moved", "matterId" : walled }, after = { "title" : "Moved", "matterId" : plain }, action = "update" );

					expect( titles( {}, here.second.token ) ).notToInclude( "Moved" );
				} );

				it( "leaves out another matter's entry that names the hidden one", function(){
					entry( "matter", plain, { "title" : "Names it by number", "related" : [ { "matterNumber" : "ZZT-WALLED-1" } ] } );
					entry( "matter", plain, { "title" : "Names it by title", "parent" : { "title" : "Hush project" } } );

					expect( titles( {}, here.second.token ) ).toBe( [ "Plain task", "Ordinary sale", "Open: an office" ] );
				} );

				it( "leaves out a kind of record nobody has said is safe, and one with no matter", function(){
					entry( "zzt_new_kind", 1, { "title" : "Unknown kind", "matterId" : plain } );
					entry( "task", 9, { "title" : "No matter" } );
					// Their own screens hide a walled proceeding's title and another matter's counts.
					entry( "deadline", 1, { "title" : "A deadline", "matterId" : plain, "proceedingTitle" : "Smith v Jones" } );
					entry( "matter_closure", 1, { "title" : "A closure", "matterId" : plain } );

					expect( titles( {}, here.second.token ) ).toBe( [ "Plain task", "Ordinary sale", "Open: an office" ] );
				} );

				it( "treats a restricted matter the same way", function(){
					queryExecute( "UPDATE matters SET restricted = 1 WHERE id = :id", { id : plain } );

					expect( titles( {}, here.second.token ) ).toBe( [ "Open: an office" ] );
				} );

			} );

		} );
	}

	/* ------------------------------------------------------------- helpers */

	private struct function newFirm( required string name, required string host ){
		var made = firms.createFirm( name = "Clog " & arguments.name, slug = PREFIX & arguments.name );
		var id   = made.getId();

		firms.addDomain( id, arguments.host, true );
		roles.seedDefaultRolesForFirm( id );
		queryExecute( "UPDATE firms SET timezone = 'Australia/Sydney' WHERE id = :id", { id : id } );

		var set = { "id" : id };

		for ( var person in { "owner" : "owner", "second" : "owner", "staff" : "staff" } ) {
			var user = users.createUser( id, person, "#person#@#arguments.host#", "demo-password-123" );

			users.assignRole( user.getId(), roles.getRoleBySlugForFirm( person == "staff" ? "staff" : "owner", id ).getId() );
			set[ person ] = { "id" : user.getId(), "token" : tokens.issue( firmId = id, userId = user.getId(), name = person ).getPlainToken() };
		}

		return set;
	}

	private numeric function newMatter( required string number, required string title ){
		queryExecute( "DELETE FROM matters WHERE firm_id = :firmId AND matter_number = :number", { firmId : here.id, number : arguments.number } );
		queryExecute(
			"INSERT INTO matters ( firm_id, matter_number, title, status, opened_on, created_at, updated_at )
			 VALUES ( :firmId, :number, :title, 'open', '2026-12-01', now(), now() )",
			{ firmId : here.id, number : arguments.number, title : arguments.title },
			{ result : "local.saved" }
		);

		return saved.generatedKey;
	}

	private function deny( required numeric matterId, required numeric userId ){
		queryExecute(
			"INSERT INTO matter_access ( firm_id, matter_id, user_id, access, reason, recorded_by_name, created_at )
			 VALUES ( :firmId, :matterId, :userId, 'deny', 'Test', 'Test', now() )",
			{ firmId : here.id, matterId : arguments.matterId, userId : arguments.userId }
		);
	}

	private numeric function entry(
		required string type,
		required numeric id,
		struct after  = {},
		struct before = {},
		string action = "create",
		struct at     = here,
		numeric by    = 0
	){
		return changeLog.record(
			firmId       = arguments.at.id,
			action       = arguments.action,
			resourceType = arguments.type,
			resourceId   = arguments.id,
			userId       = arguments.by ? arguments.by : arguments.at.owner.id,
			before       = arguments.before,
			after        = arguments.after
		).getId();
	}

	private function moment( required numeric id, required string utc ){
		queryExecute( "UPDATE api_change_log SET created_at = :utc WHERE id = :id", { utc : arguments.utc, id : arguments.id } );
	}

	private array function titlesAndIds( required string token, struct params = {}, string host = HOST ){
		var res = call( "/api/v1/change-log", "GET", arguments.params, arguments.token, arguments.host );

		expect( res.status ).toBe( 200, serializeJSON( res.body ) );
		expect( res.body.meta.total ).toBe( res.body.data.len() );

		return res.body.data;
	}

	private array function titles( struct params = {}, string token = here.owner.token, string host = HOST ){
		return titlesAndIds( arguments.token, arguments.params, arguments.host ).map( ( row ) => row.title );
	}

	private struct function call(
		required string uri,
		required string method,
		required struct params,
		required string token,
		string host = HOST
	){
		setup();

		var headers = { "Host" : arguments.host };

		if ( len( arguments.token ) ) {
			headers[ "Authorization" ] = "Bearer " & arguments.token;
		}

		var event = this.request( route = arguments.uri, params = arguments.params, headers = headers, method = arguments.method );
		var body  = event.getRenderedContent();

		return { "status" : event.getStatusCode(), "body" : isJSON( body ) ? deserializeJSON( body ) : {} };
	}

	private function cleanup(){
		queryExecute( "DELETE FROM matters WHERE firm_id IN ( SELECT id FROM firms WHERE slug LIKE :p )", { p : PREFIX & "%" } );
		queryExecute( "DELETE FROM firms WHERE slug LIKE :p", { p : PREFIX & "%" } );
	}

}
