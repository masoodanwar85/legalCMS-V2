/**
 * Matters (plan module B04): opened only from an accepted enquiry, with
 * clients, team, participants, parent and related matters, stages, custom
 * fields, a timeline, and ethical walls that hide a matter completely from
 * a walled-out user.
 *
 * Fixtures are invented names and `example.test` addresses.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-matters-";

	function beforeAll(){
		super.beforeAll();
		variables.tokens          = getInstance( "ApiTokenService@core" );
		variables.firms           = getInstance( "FirmService@core" );
		variables.users           = getInstance( "UserService@core" );
		variables.roles           = getInstance( "RoleService@core" );
		variables.staffRecords    = getInstance( "StaffRepository@core" );
		variables.contactService  = getInstance( "ContactService@clients" );
		variables.clientService   = getInstance( "ClientService@clients" );
		variables.intakeService   = getInstance( "IntakeService@clients" );
		variables.conflictService = getInstance( "ConflictService@clients" );
		variables.matterService   = getInstance( "MatterService@matters" );
		cleanup();

		variables.firm  = firms.createFirm( name = "Matters One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Matters Two", slug = PREFIX & "two" );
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

		variables.ownerUser = { id : owner.getId(), name : "Owner" };
		variables.lawyerA   = staffRecords.insert( firm.getId(), { firstName : "Alex", lastName : "Advocate", userId : owner.getId() } );
		variables.lawyerB   = staffRecords.insert( firm.getId(), { firstName : "Blair", lastName : "Barrister", userId : clerk.getId() } );
		variables.theirStaff = staffRecords.insert( other.getId(), { firstName : "Theo", lastName : "Theirs" } );
	}

	function afterAll(){
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "Matters", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			describe( "opening", function(){

				it( "opens a matter from an accepted enquiry, with its clients and team", function(){
					var enquiry = acceptedEnquiry( [ "Morgan Openwell", "Riley Openwell" ] );
					var res     = call(
						"/api/v1/matters",
						"POST",
						{ enquiryId : enquiry.id, title : "Openwell purchase", responsibleStaffId : lawyerA.id },
						clerkToken
					);

					expect( res.status ).toBe( 201, serializeJSON( res.body ) );
					expect( res.body.data.matterNumber ).toMatch( "^M[0-9]{5}$" );
					expect( res.body.data.status ).toBe( "open" );
					expect( res.body.data.openedOn ).toBe( dateFormat( now(), "yyyy-mm-dd" ) );
					expect( res.body.data.clients.len() ).toBe( 2 );
					expect( res.body.data.clients[ 1 ].isPrimary ).toBeTrue();
					expect( res.body.data.team.len() ).toBe( 1 );
					expect( res.body.data.team[ 1 ].role ).toBe( "responsible" );
					expect( res.body.data.responsibleStaffId ).toBe( lawyerA.id );
					expect( res.body.data.timeline[ 1 ].kind ).toBe( "opened" );
					expect( res.body.data.timeline[ 1 ].userName ).toBe( "Clerk" );
					expect( intakeService.get( firm.getId(), enquiry.id ).status ).toBe( "converted" );
				} );

				it( "refuses an enquiry that is not accepted, another firm's, and a missing title", function(){
					var open = intakeService.create( firm.getId(), { parties : [ { givenNames : "Not", familyName : "Yetaccepted" } ] } );

					var refused = call( "/api/v1/matters", "POST", { enquiryId : open.id, title : "Too soon" }, clerkToken );

					expect( refused.status ).toBe( 422 );
					expect( refused.body.error.fieldErrors ).toHaveKey( "enquiryId" );

					var accepted = acceptedEnquiry( [ "Has Notitle" ] );

					expect( call( "/api/v1/matters", "POST", { enquiryId : accepted.id, title : "  " }, clerkToken ).status ).toBe( 422 );
					expect(
						call( "/api/v1/matters", "POST", { enquiryId : accepted.id, title : "Not yours" }, otherOwnerToken, "#PREFIX#two.test" ).status
					).toBe( 422 );
				} );

				it( "lists and searches the firm's matters", function(){
					var made = openMatter( "Quentin Searchable", "Searchable estate" );
					var byName = call( "/api/v1/matters?q=Searchable", "GET", {}, clerkToken );

					expect( byName.status ).toBe( 200 );
					expect( byName.body.data.map( ( m ) => m.id ) ).toInclude( made.id );
					expect( byName.body.data[ 1 ].clientNames ).toInclude( "Quentin Searchable" );
					expect( call( "/api/v1/matters?q=#made.matterNumber#", "GET", {}, clerkToken ).body.data.len() ).toBe( 1 );
					expect( call( "/api/v1/matters?q=Searchable", "GET", {}, otherOwnerToken, "#PREFIX#two.test" ).body.data ).toBeEmpty();
				} );

			} );

			describe( "changing a matter", function(){

				it( "moves between open and on hold, but is not closed by changing its status", function(){
					var made = openMatter( "Casey Closer", "Status test" );
					var held = call( "/api/v1/matters/#made.id#", "PATCH", { status : "on_hold", version : made.version }, clerkToken );

					expect( held.status ).toBe( 200 );
					expect( held.body.data.timeline.map( ( e ) => e.kind ) ).toInclude( "status" );
					expect( call( "/api/v1/matters/#made.id#", "PATCH", { status : "open", version : made.version }, clerkToken ).status ).toBe( 409 );

					var refused = call( "/api/v1/matters/#made.id#", "PATCH", { status : "closed" }, ownerToken );

					expect( refused.status ).toBe( 422 );
					expect( refused.body.error.fieldErrors ).toHaveKey( "status" );
					expect( call( "/api/v1/matters/#made.id#", "GET", {}, ownerToken ).body.data.status ).toBe( "on_hold" );
				} );

				it( "puts a matter under a parent, but never in a loop", function(){
					var parent = openMatter( "Pat Parentson", "Estate of Parentson" );
					var child  = openMatter( "Pat Parentson", "Sale of the house" );

					var linked = call( "/api/v1/matters/#child.id#", "PATCH", { parentMatterId : parent.id }, clerkToken );

					expect( linked.status ).toBe( 200 );
					expect( linked.body.data.parent.id ).toBe( parent.id );
					expect( call( "/api/v1/matters/#parent.id#", "GET", {}, clerkToken ).body.data.children[ 1 ].id ).toBe( child.id );

					var loop = call( "/api/v1/matters/#parent.id#", "PATCH", { parentMatterId : child.id }, clerkToken );

					expect( loop.status ).toBe( 422 );
					expect( loop.body.error.fieldErrors ).toHaveKey( "parentMatterId" );
					expect( call( "/api/v1/matters/#parent.id#", "PATCH", { parentMatterId : parent.id }, clerkToken ).status ).toBe( 422 );
				} );

				it( "keeps stages to their matter type", function(){
					var area  = getInstance( "PracticeAreaRepository@setup" ).insert( firm.getId(), { name : "Property #createUUID()#" } );
					var typeA = getInstance( "MatterTypeRepository@setup" ).insert( firm.getId(), { practiceAreaId : area.id, name : "Purchase" } );
					var typeB = getInstance( "MatterTypeRepository@setup" ).insert( firm.getId(), { practiceAreaId : area.id, name : "Lease" } );
					var stage = call( "/api/v1/matter-stages", "POST", { name : "Exchange", matterTypeId : typeA.id }, ownerToken );

					expect( stage.status ).toBe( 201 );

					var made = openMatter( "Stella Stager", "Stage test" );

					expect( call( "/api/v1/matters/#made.id#", "PATCH", { matterTypeId : typeB.id, stageId : stage.body.data.id }, clerkToken ).status ).toBe( 422 );

					var good = call( "/api/v1/matters/#made.id#", "PATCH", { matterTypeId : typeA.id, stageId : stage.body.data.id }, clerkToken );

					expect( good.status ).toBe( 200 );
					expect( good.body.data.stageName ).toBe( "Exchange" );
					expect( good.body.data.timeline.map( ( e ) => e.kind ) ).toInclude( "stage" );

					// A new type drops the old type's stage.
					var moved = call( "/api/v1/matters/#made.id#", "PATCH", { matterTypeId : typeB.id }, clerkToken );

					expect( moved.status ).toBe( 200 );
					expect( moved.body.data.stageId ).toBe( "" );

					// A stage that is switched off cannot be chosen.
					var retired = call( "/api/v1/matter-stages", "POST", { name : "Retired", matterTypeId : typeB.id, isActive : false }, ownerToken );

					expect( retired.status ).toBe( 201 );
					expect( call( "/api/v1/matters/#made.id#", "PATCH", { stageId : retired.body.data.id }, clerkToken ).status ).toBe( 422 );
				} );

				it( "stores custom field values by type, and refuses bad ones", function(){
					var key    = "zz_#left( replace( createUUID(), '-', '', 'all' ), 8 )#";
					var choice = call(
						"/api/v1/matter-custom-fields",
						"POST",
						{ fieldKey : lCase( key ), label : "Settlement mode", fieldType : "choice", choices : [ "PEXA", "Paper" ] },
						ownerToken
					);

					expect( choice.status ).toBe( 201, serializeJSON( choice.body ) );

					var made  = openMatter( "Cora Customs", "Custom field test" );
					var input = {};

					input[ lCase( key ) ] = "Carrier pigeon";

					expect( call( "/api/v1/matters/#made.id#", "PATCH", { customFields : input }, clerkToken ).status ).toBe( 422 );

					input[ lCase( key ) ] = "PEXA";

					var saved = call( "/api/v1/matters/#made.id#", "PATCH", { customFields : input }, clerkToken );
					var shown = saved.body.data.customFields.filter( ( f ) => f.fieldKey == lCase( key ) );

					expect( shown[ 1 ].value ).toBe( "PEXA" );
					expect( call( "/api/v1/matter-custom-fields/#choice.body.data.id#", "DELETE", {}, ownerToken ).status ).toBe( 409 );
					expect( call( "/api/v1/matter-custom-fields/#choice.body.data.id#", "PATCH", { isActive : false }, ownerToken ).status ).toBe( 200 );
				} );

			} );

			describe( "people and links", function(){

				it( "adds clients, keeps at least one, and refuses another firm's", function(){
					var made    = openMatter( "Una Onlyclient", "Clients test" );
					var extra   = contactService.create( firm.getId(), { kind : "individual", individual : { givenNames : "Ezra", familyName : "Extra" } } );
					var client  = clientService.create( firm.getId(), { contactId : extra.id } );
					var theirs  = clientService.create(
						other.getId(),
						{ contactId : contactService.create( other.getId(), { kind : "individual", individual : { familyName : "Theirs" } } ).id }
					);

					expect( call( "/api/v1/matter-clients/#made.clients[ 1 ].id#", "DELETE", {}, clerkToken ).status ).toBe( 422 );

					var added = call( "/api/v1/matter-clients", "POST", { matterId : made.id, clientId : client.id, isPrimary : true }, clerkToken );

					expect( added.status ).toBe( 201 );
					expect( added.body.data[ 1 ].clientId ).toBe( client.id );
					expect( added.body.data[ 1 ].isPrimary ).toBeTrue();
					expect( call( "/api/v1/matter-clients", "POST", { matterId : made.id, clientId : client.id }, clerkToken ).status ).toBe( 409 );
					expect( call( "/api/v1/matter-clients", "POST", { matterId : made.id, clientId : theirs.id }, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/matter-clients/#made.clients[ 1 ].id#", "DELETE", {}, clerkToken ).status ).toBe( 204 );
				} );

				it( "keeps one responsible person on the team", function(){
					var made = openMatter( "Tess Teamwork", "Team test", lawyerA.id );

					var team = call( "/api/v1/matter-team-members", "POST", { matterId : made.id, staffId : lawyerB.id, role : "responsible" }, clerkToken );

					expect( team.status ).toBe( 201 );

					var roles = {};
					for ( var member in team.body.data ) {
						roles[ member.staffId ] = member.role;
					}

					expect( roles[ lawyerB.id ] ).toBe( "responsible" );
					expect( roles[ lawyerA.id ] ).toBe( "lawyer" );
					expect( call( "/api/v1/matters/#made.id#", "GET", {}, clerkToken ).body.data.responsibleStaffId ).toBe( lawyerB.id );
					expect( call( "/api/v1/matter-team-members", "POST", { matterId : made.id, staffId : theirStaff.id, role : "lawyer" }, clerkToken ).status ).toBe( 422 );
				} );

				it( "adds participants and related matters", function(){
					var made     = openMatter( "Opal Original", "Dispute with neighbour" );
					var related  = openMatter( "Opal Original", "Fence repair" );
					var neighbour = contactService.create( firm.getId(), { kind : "individual", individual : { givenNames : "Ned", familyName : "Neighbour" } } );

					var part = call(
						"/api/v1/matter-participants",
						"POST",
						{ matterId : made.id, contactId : neighbour.id, role : "other_party" },
						clerkToken
					);

					expect( part.status ).toBe( 201 );
					expect( part.body.data[ 1 ].name ).toBe( "Ned Neighbour" );

					var link = call( "/api/v1/matter-relationships", "POST", { matterId : made.id, relatedMatterId : related.id, note : "Same fence" }, clerkToken );

					expect( link.status ).toBe( 201 );
					expect( link.body.data[ 1 ].id ).toBe( related.id );
					expect( link.body.data[ 1 ].note ).toBe( "Same fence" );
					expect( call( "/api/v1/matter-relationships", "POST", { matterId : related.id, relatedMatterId : made.id }, clerkToken ).status ).toBe( 409 );
					expect( call( "/api/v1/matters/#related.id#", "GET", {}, clerkToken ).body.data.related[ 1 ].id ).toBe( made.id );
					expect( call( "/api/v1/matter-relationships", "POST", { matterId : made.id, relatedMatterId : made.id }, clerkToken ).status ).toBe( 422 );
				} );

				it( "adds notes to the timeline", function(){
					var made = openMatter( "Nora Notes", "Notes test" );
					var res  = call( "/api/v1/matter-events", "POST", { matterId : made.id, summary : "Called the client", body : "Left a message." }, clerkToken );

					expect( res.status ).toBe( 201 );
					expect( res.body.data[ 1 ].kind ).toBe( "note" );

					var listed = call( "/api/v1/matter-events?matterId=#made.id#", "GET", {}, clerkToken );

					expect( listed.body.data.len() ).toBeGTE( 2 );
				} );

			} );

			describe( "ethical walls", function(){

				it( "hides a matter completely from a user who is walled out", function(){
					var made = openMatter( "Wanda Walled", "Wall test" );

					var wall = call( "/api/v1/matter-access", "POST", { matterId : made.id, userId : clerk.getId(), access : "deny", reason : "Acted for the other side" }, ownerToken );

					expect( wall.status ).toBe( 201, serializeJSON( wall.body ) );
					expect( call( "/api/v1/matters/#made.id#", "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/matters?q=Wall test", "GET", {}, clerkToken ).body.data ).toBeEmpty();
					expect( call( "/api/v1/matter-events?matterId=#made.id#", "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/matter-events", "POST", { matterId : made.id, summary : "Sneaky" }, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/matter-team-members", "POST", { matterId : made.id, staffId : lawyerB.id, role : "lawyer" }, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/matters/#made.id#", "GET", {}, ownerToken ).status ).toBe( 200 );

					// Another matter cannot be linked to it, or put under it, by the walled-out user.
					var mine = openMatter( "Wanda Walled", "Unwalled sibling" );

					expect( call( "/api/v1/matter-relationships", "POST", { matterId : mine.id, relatedMatterId : made.id }, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/matters/#mine.id#", "PATCH", { parentMatterId : made.id }, clerkToken ).status ).toBe( 422 );
				} );

				it( "does not show a walled-out user even the id of a hidden parent", function(){
					var hidden = openMatter( "Pia Parent", "Hidden parent" );
					var child  = openMatter( "Pia Parent", "Visible child" );

					expect( call( "/api/v1/matters/#child.id#", "PATCH", { parentMatterId : hidden.id }, ownerToken ).status ).toBe( 200 );
					expect( call( "/api/v1/matter-access", "POST", { matterId : hidden.id, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBe( 201 );

					var seen = call( "/api/v1/matters/#child.id#", "GET", {}, clerkToken );

					expect( seen.status ).toBe( 200 );
					expect( seen.body.data.parentMatterId ).toBe( "" );
					expect( seen.body.data.parent ).toBeEmpty();

					// Nor move the child out from under it.
					expect( call( "/api/v1/matters/#child.id#", "PATCH", { parentMatterId : 0 }, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/matters/#child.id#", "GET", {}, ownerToken ).body.data.parentMatterId ).toBe( hidden.id );
				} );

				it( "restricts a matter to named people, and never to nobody", function(){
					var made = openMatter( "Rhea Restricted", "Restricted test" );
					var res  = call( "/api/v1/matters/#made.id#/restrict", "POST", {}, ownerToken );

					expect( res.status ).toBe( 200, serializeJSON( res.body ) );
					expect( res.body.data.restricted ).toBeTrue();
					expect( call( "/api/v1/matters/#made.id#", "GET", {}, clerkToken ).status ).toBe( 404 );

					var entries = call( "/api/v1/matter-access?matterId=#made.id#", "GET", {}, ownerToken ).body.data;

					expect( entries.len() ).toBe( 1 );
					expect( entries[ 1 ].access ).toBe( "allow" );
					expect( call( "/api/v1/matter-access/#entries[ 1 ].id#", "DELETE", {}, ownerToken ).status ).toBe( 422 );

					call( "/api/v1/matter-access", "POST", { matterId : made.id, userId : clerk.getId(), access : "allow" }, ownerToken );

					expect( call( "/api/v1/matters/#made.id#", "GET", {}, clerkToken ).status ).toBe( 200 );
				} );

				it( "does not let anyone wall themselves out, or staff manage walls", function(){
					var made = openMatter( "Sam Selfwall", "Self wall test" );

					expect( call( "/api/v1/matter-access", "POST", { matterId : made.id, userId : owner.getId(), access : "deny" }, ownerToken ).status ).toBe( 422 );
					expect( call( "/api/v1/matter-access", "POST", { matterId : made.id, userId : owner.getId(), access : "deny" }, clerkToken ).status ).toBe( 403 );
					expect( call( "/api/v1/matters/#made.id#/restrict", "POST", {}, clerkToken ).status ).toBe( 403 );
					expect(
						call( "/api/v1/matter-access", "POST", { matterId : made.id, userId : otherOwner.getId(), access : "deny" }, ownerToken ).status
					).toBe( 422 );
				} );

			} );

			describe( "firms", function(){

				it( "keeps one firm's matters away from another", function(){
					var made = openMatter( "Ivy Isolated", "Isolation test" );
					var host = "#PREFIX#two.test";

					expect( call( "/api/v1/matters/#made.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/matters/#made.id#", "PATCH", { title : "Mine now" }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/matter-events?matterId=#made.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/matter-clients/#made.clients[ 1 ].id#", "DELETE", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/matter-access?matterId=#made.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
				} );

				it( "takes its matters with it", function(){
					var doomed = firms.createFirm( name = "Matters Doomed", slug = PREFIX & "doomed" );
					var user   = { id : 0, name : "Test" };
					var enquiry = intakeService.create( doomed.getId(), { parties : [ { familyName : "Doomed" } ] } );
					var check   = conflictService.run( doomed.getId(), enquiry.id, user );

					conflictService.decide( doomed.getId(), check.id, { outcome : "no_conflict" }, user );
					intakeService.accept( doomed.getId(), enquiry.id, 0 );

					var made = matterService.open( doomed.getId(), user, { enquiryId : enquiry.id, title : "Doomed matter" } );

					getInstance( "MatterSetupService@matters" ).createStage( doomed.getId(), { name : "Doomed stage" } );

					queryExecute( "DELETE FROM firms WHERE id = :id", { id : doomed.getId() } );

					var left = queryExecute(
						"
						SELECT ( SELECT COUNT(*) FROM matters WHERE firm_id = :id )
						     + ( SELECT COUNT(*) FROM matter_clients WHERE firm_id = :id )
						     + ( SELECT COUNT(*) FROM matter_events WHERE firm_id = :id )
						     + ( SELECT COUNT(*) FROM matter_stages WHERE firm_id = :id ) AS n
						",
						{ id : doomed.getId() }
					);

					expect( made.id ).toBeGT( 0 );
					expect( val( left.n ) ).toBe( 0 );
				} );

			} );

		} );
	}

	/* ----------------------------------------------------------- helpers */

	/** An enquiry with these prospective clients, cleared and accepted. */
	private struct function acceptedEnquiry( required array names ){
		var partyList = [];

		for ( var name in arguments.names ) {
			partyList.append( { givenNames : listFirst( name, " " ), familyName : listRest( name, " " ) } );
		}

		var enquiry = intakeService.create( firm.getId(), { parties : partyList } );
		var check   = conflictService.run( firm.getId(), enquiry.id, ownerUser );

		conflictService.decide( firm.getId(), check.id, { outcome : "no_conflict", reasons : "Checked." }, ownerUser );

		return intakeService.accept( firm.getId(), enquiry.id, 0 );
	}

	private struct function openMatter( required string clientName, required string title, numeric responsibleId = 0 ){
		var input = { enquiryId : acceptedEnquiry( [ arguments.clientName ] ).id, title : arguments.title };

		if ( arguments.responsibleId > 0 ) {
			input[ "responsibleStaffId" ] = arguments.responsibleId;
		}

		var res = call( "/api/v1/matters", "POST", input, ownerToken );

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
	 * Matters go first, then the firms. Deleting a firm that still holds
	 * matters in one statement can pass MySQL's limit on how many tables one
	 * cascade may touch (matters are reached from the firm along many paths).
	 */
	private function cleanup(){
		var firmIds = "SELECT id FROM firms WHERE slug LIKE :p";

		queryExecute( "UPDATE matters SET parent_matter_id = NULL WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "DELETE FROM matters WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "DELETE FROM firms WHERE slug LIKE :p", { p : PREFIX & "%" } );
	}

}
