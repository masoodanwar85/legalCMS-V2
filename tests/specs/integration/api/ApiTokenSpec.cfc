/**
 * API credentials.
 *
 * A token is a long-lived credential that works outside the browser, so the
 * specs that matter are the refusals and the storage: that the plain token is
 * never in the database, and that revoking, expiry, deactivation and the wrong
 * firm all stop it working.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-api-";

	function beforeAll(){
		super.beforeAll();
		variables.tokens = getInstance( "ApiTokenService@core" );
		variables.firms  = getInstance( "FirmService@core" );
		variables.users  = getInstance( "UserService@core" );
		variables.roles  = getInstance( "RoleService@core" );
		cleanup();
		seed();
	}

	function afterAll(){
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "API tokens", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			describe( "issuing one", function(){

				it( "returns the plain token exactly once", function(){
					var issued = tokens.issue( firmId = firm.getId(), userId = owner.getId(), name = "CI" );

					expect( issued.getPlainToken() ).toStartWith( tokens.PREFIX );
					expect( len( issued.getPlainToken() ) ).toBeGT( 40 );

					// Read back from storage, the secret is gone for good.
					var reloaded = tokens.getForFirm( firm.getId() )
						.filter( ( t ) => t.getId() == issued.getId() )[ 1 ];

					expect( reloaded.getPlainToken() ).toBe( "" );
				} );

				it( "never stores the token itself", function(){
					var issued = tokens.issue( firmId = firm.getId(), userId = owner.getId(), name = "Storage" );

					var row = queryExecute(
						"SELECT token_hash, prefix FROM api_tokens WHERE id = :id",
						{ id : issued.getId() }
					);

					// A database that leaks must not hand over working credentials.
					expect( row.token_hash ).notToBe( issued.getPlainToken() );
					expect( row.token_hash ).toBe( tokens.hashToken( issued.getPlainToken() ) );
					expect( issued.getPlainToken() ).toInclude( row.prefix );
				} );

				it( "produces a different token every time", function(){
					var a = tokens.issue( firmId = firm.getId(), userId = owner.getId(), name = "A" );
					var b = tokens.issue( firmId = firm.getId(), userId = owner.getId(), name = "B" );

					expect( a.getPlainToken() ).notToBe( b.getPlainToken() );
				} );

				it( "needs a name, so it can be recognised later", function(){
					expect( function(){
						tokens.issue( firmId = firm.getId(), userId = owner.getId(), name = "  " );
					} ).toThrow( type = "Api.InvalidToken" );
				} );

				it( "refuses a user from another firm", function(){
					expect( function(){
						tokens.issue( firmId = firm.getId(), userId = stranger.getId(), name = "X" );
					} ).toThrow( type = "Api.CrossTenantUser" );
				} );

				it( "refuses an unknown firm or user", function(){
					expect( function(){
						tokens.issue( firmId = 987654321, userId = owner.getId(), name = "X" );
					} ).toThrow( type = "Api.FirmNotFound" );

					expect( function(){
						tokens.issue( firmId = firm.getId(), userId = 987654321, name = "X" );
					} ).toThrow( type = "Api.UserNotFound" );
				} );

			} );

			describe( "resolving one", function(){

				it( "identifies the user and firm", function(){
					var issued   = tokens.issue( firmId = firm.getId(), userId = owner.getId(), name = "Resolve" );
					var resolved = tokens.resolve( issued.getPlainToken() );

					expect( isNull( resolved ) ).toBeFalse();
					expect( resolved.user.getId() ).toBe( owner.getId() );
					expect( resolved.firm.getId() ).toBe( firm.getId() );
				} );

				it( "refuses anything that is not a token", function(){
					for ( var attempt in [ "", "   ", "lcms_nope", "Bearer x", tokens.PREFIX & repeatString( "a", 64 ) ] ) {
						expect( isNull( tokens.resolve( attempt ) ) ).toBeTrue( "[#attempt#] must not resolve" );
					}
				} );

				it( "stops working the moment it is revoked", function(){
					var issued = tokens.issue( firmId = firm.getId(), userId = owner.getId(), name = "Revoke" );

					expect( isNull( tokens.resolve( issued.getPlainToken() ) ) ).toBeFalse();

					tokens.revoke( issued.getId(), firm.getId() );

					expect( isNull( tokens.resolve( issued.getPlainToken() ) ) ).toBeTrue();
				} );

				it( "stops working once it has expired", function(){
					var issued = tokens.issue(
						firmId    = firm.getId(),
						userId    = owner.getId(),
						name      = "Expired",
						expiresAt = dateAdd( "d", -1, now() )
					);

					expect( isNull( tokens.resolve( issued.getPlainToken() ) ) ).toBeTrue();
				} );

				it( "stops working when the user is deactivated", function(){
					var temp   = users.createUser( firm.getId(), "Temp", "temp@#PREFIX#one.test", "demo-password-123" );
					var issued = tokens.issue( firmId = firm.getId(), userId = temp.getId(), name = "Temp" );

					expect( isNull( tokens.resolve( issued.getPlainToken() ) ) ).toBeFalse();

					users.deactivateUser( temp.getId() );

					// A token is the user's authority; suspending them suspends it.
					expect( isNull( tokens.resolve( issued.getPlainToken() ) ) ).toBeTrue();
				} );

			} );

			describe( "revoking", function(){

				it( "refuses to revoke another firm's token", function(){
					var issued = tokens.issue( firmId = firm.getId(), userId = owner.getId(), name = "Mine" );

					expect( function(){
						tokens.revoke( issued.getId(), other.getId() );
					} ).toThrow( type = "Api.TokenNotFound" );

					// And it still works, because nothing happened.
					expect( isNull( tokens.resolve( issued.getPlainToken() ) ) ).toBeFalse();
				} );

				it( "reports status separately for revoked and expired", function(){
					var revoked = tokens.issue( firmId = firm.getId(), userId = owner.getId(), name = "R" );
					tokens.revoke( revoked.getId(), firm.getId() );

					var expired = tokens.issue(
						firmId    = firm.getId(),
						userId    = owner.getId(),
						name      = "E",
						expiresAt = dateAdd( "d", -1, now() )
					);

					var byId = {};
					for ( var t in tokens.getForFirm( firm.getId() ) ) {
						byId[ t.getId() ] = t;
					}

					// "Turned off" and "ran out" are different things to show
					// someone.
					expect( byId[ revoked.getId() ].getStatus() ).toBe( "revoked" );
					expect( byId[ expired.getId() ].getStatus() ).toBe( "expired" );
				} );

			} );

		} );
	}

	private function seed(){
		variables.firm  = firms.createFirm( name = "Api One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Api Two", slug = PREFIX & "two" );

		firms.addDomain( firm.getId(), "#PREFIX#one.test", true );
		roles.seedDefaultRolesForFirm( firm.getId() );

		variables.owner = users.createUser( firm.getId(), "Owner", "owner@#PREFIX#one.test", "demo-password-123" );
		users.assignRole( owner.getId(), roles.getRoleBySlugForFirm( "owner", firm.getId() ).getId() );

		variables.stranger = users.createUser( other.getId(), "Stranger", "s@#PREFIX#two.test", "demo-password-123" );
	}

	private function cleanup(){
		queryExecute( "DELETE FROM firms WHERE slug LIKE :p", { p : PREFIX & "%" } );
	}

}
