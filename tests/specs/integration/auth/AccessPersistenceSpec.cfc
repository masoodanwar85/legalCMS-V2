/**
 * Group 2 against a real MySQL schema.
 *
 * The guarantees that matter most in a shared-database tenancy model are
 * enforced by indexes and composite foreign keys, not by CFML: email uniqueness
 * scoped per firm, role slugs scoped per firm, and — above all — the
 * impossibility of assigning one firm's role to another firm's user. Stubbing
 * those away would test nothing, so they are exercised here directly against
 * the repositories, bypassing the service pre-checks.
 *
 * Requires migrations to have run: `box migrate up`.
 *
 * Every row created here hangs off a `zzt-acc-` firm and is removed afterwards.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX   = "zzt-acc-";
	variables.PASSWORD = "correct-horse-battery";

	function beforeAll(){
		super.beforeAll();
		variables.firms    = getInstance( "FirmService@core" );
		variables.users    = getInstance( "UserService@core" );
		variables.roles    = getInstance( "RoleService@core" );
		variables.auth     = getInstance( "AuthorizationService@core" );
		variables.userRepo = getInstance( "UserRepository@core" );
		variables.roleRepo = getInstance( "RoleRepository@core" );
		variables.context  = getInstance( "TenantContext@core" );
		cleanup();
	}

	function afterAll(){
		cleanup();
		context.clear();
		super.afterAll();
	}

	function run(){
		describe( "Access persistence", function(){

			beforeEach( function(){
				context.clear();
			} );

			afterEach( function(){
				context.clear();
				cleanup();
			} );

			describe( "creating users", function(){

				it( "round-trips a firm user", function(){
					var firm = newFirm( "One" );
					var user = users.createUser( firm.getId(), "Ada", "ada@client.com", PASSWORD );

					expect( user.getId() ).toBeGT( 0 );

					var loaded = userRepo.findById( user.getId() );

					expect( loaded.getName() ).toBe( "Ada" );
					expect( loaded.getEmail() ).toBe( "ada@client.com" );
					expect( loaded.getFirmId() ).toBe( firm.getId() );
					expect( loaded.isSuperAdmin() ).toBeFalse();
					expect( loaded.isActive() ).toBeTrue();
				} );

				it( "stores only a hash of the password", function(){
					var firm   = newFirm( "Two" );
					var user   = users.createUser( firm.getId(), "Ada", "ada@client.com", PASSWORD );
					var loaded = userRepo.findById( user.getId() );

					expect( loaded.getPasswordHash() ).notToBe( PASSWORD );
					expect( loaded.getPasswordHash() ).toStartWith( "$2" );
					expect( users.verifyPassword( loaded, PASSWORD ) ).toBeTrue();
					expect( users.verifyPassword( loaded, "wrong-password-here" ) ).toBeFalse();
				} );

				it( "keeps the password hash out of the memento", function(){
					var firm   = newFirm( "Three" );
					var user   = users.createUser( firm.getId(), "Ada", "ada@client.com", PASSWORD );
					var struct = user.getMemento();

					expect( struct ).notToHaveKey( "passwordHash" );
					expect( serializeJSON( struct ) ).notToInclude( "$2" );
				} );

				it( "refuses a duplicate email on the same firm", function(){
					var firm = newFirm( "Four" );
					users.createUser( firm.getId(), "Ada", "ada@client.com", PASSWORD );

					expect( function(){
						users.createUser( firm.getId(), "Ada Two", "ada@client.com", PASSWORD );
					} ).toThrow( type = "Auth.EmailAlreadyTaken" );
				} );

				it( "enforces that in the database, not only in the service", function(){
					var firm = newFirm( "Five" );
					var user = users.createUser( firm.getId(), "Ada", "ada@client.com", PASSWORD );

					// Straight at the repository, skipping the pre-check.
					expect( function(){
						userRepo.create(
							getInstance( "User@core" )
								.setFirmId( firm.getId() )
								.setName( "Impostor" )
								.setEmail( "ada@client.com" )
								.setPasswordHash( "irrelevant" )
						);
					} ).toThrow( type = "Auth.EmailAlreadyTaken" );
				} );

				it( "allows the same email on two different firms", function(){
					var firmA = newFirm( "Six A" );
					var firmB = newFirm( "Six B" );

					var a = users.createUser( firmA.getId(), "Ada", "ada@shared.com", PASSWORD );
					var b = users.createUser( firmB.getId(), "Ada", "ada@shared.com", PASSWORD );

					expect( a.getId() ).notToBe( b.getId() );
					expect( a.getFirmId() ).notToBe( b.getFirmId() );
				} );

				it( "finds a user by email only within their own firm", function(){
					var firmA = newFirm( "Seven A" );
					var firmB = newFirm( "Seven B" );
					var a     = users.createUser( firmA.getId(), "Ada", "ada@shared.com", PASSWORD );

					expect( users.getUserByEmailForFirm( "ada@shared.com", firmA.getId() ).getId() ).toBe( a.getId() );
					expect( isNull( users.getUserByEmailForFirm( "ada@shared.com", firmB.getId() ) ) ).toBeTrue();
				} );

			} );

			describe( "super admins", function(){

				it( "are stored with no firm", function(){
					var admin  = newSuperAdmin( "root-one" );
					var loaded = userRepo.findById( admin.getId() );

					expect( loaded.isSuperAdmin() ).toBeTrue();
					expect( isNull( loaded.getFirmId() ) ).toBeTrue();
				} );

				it( "collide with each other on email despite the NULL firm", function(){
					newSuperAdmin( "root-two" );

					expect( function(){
						users.createSuperAdmin( "Root Again", "#PREFIX#root-two@platform.com", PASSWORD );
					} ).toThrow( type = "Auth.EmailAlreadyTaken" );
				} );

				it( "do not collide with a firm user at the same address", function(){
					var firm = newFirm( "Eight" );

					users.createSuperAdmin( "Root", "#PREFIX#root-three@platform.com", PASSWORD );

					expect( function(){
						users.createUser( firm.getId(), "Also Root", "#PREFIX#root-three@platform.com", PASSWORD );
					} ).notToThrow();
				} );

				it( "are not returned when listing a firm's users", function(){
					var firm = newFirm( "Nine" );
					newSuperAdmin( "root-four" );
					users.createUser( firm.getId(), "Ada", "ada@client.com", PASSWORD );

					var firmUsers = users.getUsersForFirm( firm.getId() );

					expect( firmUsers.len() ).toBe( 1 );
					expect( firmUsers[ 1 ].getName() ).toBe( "Ada" );
				} );

			} );

			describe( "seeding default roles", function(){

				it( "gives a new firm one role per definition", function(){
					var firm  = newFirm( "Ten" );
					var seeded = roles.seedDefaultRolesForFirm( firm.getId() );

					var slugs = seeded.map( ( r ) => r.getSlug() );

					for ( var definition in roles.getDefaultRoleDefinitions() ) {
						expect( slugs ).toInclude( definition.slug );
					}
				} );

				it( "grants the owner every core permission", function(){
					var firm = newFirm( "Eleven" );
					roles.seedDefaultRolesForFirm( firm.getId() );

					var owner   = roles.getRoleBySlugForFirm( "owner", firm.getId() );
					var granted = roles.getPermissions( owner.getId() );

					expect( granted ).toInclude( "users.delete" );
					expect( granted ).toInclude( "roles.delete" );
					expect( granted ).toInclude( "firm.settings.manage" );
					expect( granted.len() ).toBe( roles.getAllPermissions().len() );
				} );

				it( "gives staff a strictly smaller set", function(){
					var firm = newFirm( "Twelve" );
					roles.seedDefaultRolesForFirm( firm.getId() );

					var editor = roles.getPermissions( roles.getRoleBySlugForFirm( "staff", firm.getId() ).getId() );

					expect( editor ).toInclude( "firm.view" );
					expect( editor ).notToInclude( "users.delete" );
					expect( editor ).notToInclude( "firm.update" );
				} );

				it( "is idempotent", function(){
					var firm = newFirm( "Thirteen" );

					roles.seedDefaultRolesForFirm( firm.getId() );
					var second = roles.seedDefaultRolesForFirm( firm.getId() );

					// One role per definition, not two sets of them. Counted
					// from the definitions rather than hard-coded, so adding a
					// default role is not a failing spec about idempotency.
					expect( second.len() ).toBe( roles.getDefaultRoleDefinitions().len() );
				} );

			} );

			describe( "per-firm custom roles", function(){

				it( "creates a role owned by the firm", function(){
					var firm = newFirm( "Fourteen" );
					var role = roles.createRole( firm.getId(), "Content Reviewer" );

					expect( role.getFirmId() ).toBe( firm.getId() );
					expect( role.getSlug() ).toBe( "content-reviewer" );
				} );

				it( "refuses a duplicate slug on the same firm", function(){
					var firm = newFirm( "Fifteen" );
					roles.createRole( firm.getId(), "Reviewer" );

					expect( function(){
						roles.createRole( firm.getId(), "Reviewer" );
					} ).toThrow( type = "Auth.RoleSlugAlreadyTaken" );
				} );

				it( "allows the same slug on a different firm", function(){
					var firmA = newFirm( "Sixteen A" );
					var firmB = newFirm( "Sixteen B" );

					var a = roles.createRole( firmA.getId(), "Reviewer" );
					var b = roles.createRole( firmB.getId(), "Reviewer" );

					expect( a.getSlug() ).toBe( b.getSlug() );
					expect( a.getId() ).notToBe( b.getId() );
				} );

				it( "only lists roles of the firm asked for", function(){
					var firmA = newFirm( "Seventeen A" );
					var firmB = newFirm( "Seventeen B" );

					roles.createRole( firmA.getId(), "Only Mine" );

					expect( roles.getRolesForFirm( firmB.getId() ).len() ).toBe( 0 );
					expect( roles.getRolesForFirm( firmA.getId() ).len() ).toBe( 1 );
				} );

			} );

			describe( "granting permissions to a role", function(){

				it( "grants and reads back", function(){
					var firm = newFirm( "Eighteen" );
					var role = roles.createRole( firm.getId(), "Reviewer" );

					roles.grantPermission( role.getId(), "users.view" );

					expect( roles.getPermissions( role.getId() ) ).toInclude( "users.view" );
				} );

				it( "is idempotent", function(){
					var firm = newFirm( "Nineteen" );
					var role = roles.createRole( firm.getId(), "Reviewer" );

					roles.grantPermission( role.getId(), "users.view" );
					roles.grantPermission( role.getId(), "users.view" );

					expect( roles.getPermissions( role.getId() ).len() ).toBe( 1 );
				} );

				it( "revokes", function(){
					var firm = newFirm( "Twenty" );
					var role = roles.createRole( firm.getId(), "Reviewer" );

					roles.grantPermissions( role.getId(), [ "users.view", "users.create" ] );
					roles.revokePermission( role.getId(), "users.create" );

					var granted = roles.getPermissions( role.getId() );
					expect( granted ).toInclude( "users.view" );
					expect( granted ).notToInclude( "users.create" );
				} );

				it( "refuses a permission that is not in the catalogue", function(){
					var firm = newFirm( "Twentyone" );
					var role = roles.createRole( firm.getId(), "Reviewer" );

					expect( function(){
						roles.grantPermission( role.getId(), "not.a.real.permission" );
					} ).toThrow( type = "Auth.PermissionNotFound" );
				} );

				it( "rejects a whole batch containing an unknown slug", function(){
					var firm = newFirm( "Twentytwo" );
					var role = roles.createRole( firm.getId(), "Reviewer" );

					expect( function(){
						roles.grantPermissions( role.getId(), [ "users.view", "not.real" ] );
					} ).toThrow( type = "Auth.PermissionNotFound" );

					// Nothing partially applied.
					expect( roles.getPermissions( role.getId() ).len() ).toBe( 0 );
				} );

				it( "leaves a role untouched when a sync set is invalid", function(){
					var firm = newFirm( "Twentythree" );
					var role = roles.createRole( firm.getId(), "Reviewer" );
					roles.grantPermission( role.getId(), "users.view" );

					expect( function(){
						roles.syncPermissions( role.getId(), [ "users.create", "not.real" ] );
					} ).toThrow( type = "Auth.PermissionNotFound" );

					expect( roles.getPermissions( role.getId() ) ).toInclude( "users.view" );
				} );

				it( "replaces the set on a valid sync", function(){
					var firm = newFirm( "Twentyfour" );
					var role = roles.createRole( firm.getId(), "Reviewer" );
					roles.grantPermission( role.getId(), "users.view" );

					roles.syncPermissions( role.getId(), [ "roles.view" ] );

					var granted = roles.getPermissions( role.getId() );
					expect( granted ).toBe( [ "roles.view" ] );
				} );

			} );

			describe( "assigning roles to users", function(){

				it( "assigns a role from the user's own firm", function(){
					var firm = newFirm( "Twentyfive" );
					var user = users.createUser( firm.getId(), "Ada", "ada@client.com", PASSWORD );
					var role = roles.createRole( firm.getId(), "Reviewer" );

					users.assignRole( user.getId(), role.getId() );

					expect( users.getRoles( user.getId() ).len() ).toBe( 1 );
					expect( users.getRoles( user.getId() )[ 1 ].getSlug() ).toBe( "reviewer" );
				} );

				it( "is idempotent", function(){
					var firm = newFirm( "Twentysix" );
					var user = users.createUser( firm.getId(), "Ada", "ada@client.com", PASSWORD );
					var role = roles.createRole( firm.getId(), "Reviewer" );

					users.assignRole( user.getId(), role.getId() );
					users.assignRole( user.getId(), role.getId() );

					expect( users.getRoles( user.getId() ).len() ).toBe( 1 );
				} );

				it( "accumulates permissions across several roles", function(){
					var firm  = newFirm( "Twentyseven" );
					var user  = users.createUser( firm.getId(), "Ada", "ada@client.com", PASSWORD );
					var one   = roles.createRole( firm.getId(), "Role One" );
					var two   = roles.createRole( firm.getId(), "Role Two" );

					roles.grantPermission( one.getId(), "users.view" );
					roles.grantPermission( two.getId(), "roles.view" );
					users.assignRole( user.getId(), one.getId() );
					users.assignRole( user.getId(), two.getId() );

					var held = auth.getPermissionsFor( userRepo.findById( user.getId() ) );

					expect( held ).toInclude( "users.view" );
					expect( held ).toInclude( "roles.view" );
				} );

				it( "does not duplicate a permission granted by two roles", function(){
					var firm = newFirm( "Twentyeight" );
					var user = users.createUser( firm.getId(), "Ada", "ada@client.com", PASSWORD );
					var one  = roles.createRole( firm.getId(), "Role One" );
					var two  = roles.createRole( firm.getId(), "Role Two" );

					roles.grantPermission( one.getId(), "users.view" );
					roles.grantPermission( two.getId(), "users.view" );
					users.assignRole( user.getId(), one.getId() );
					users.assignRole( user.getId(), two.getId() );

					expect( auth.getPermissionsFor( userRepo.findById( user.getId() ) ).len() ).toBe( 1 );
				} );

				it( "removes a role and the permissions it carried", function(){
					var firm = newFirm( "Twentynine" );
					var user = users.createUser( firm.getId(), "Ada", "ada@client.com", PASSWORD );
					var role = roles.createRole( firm.getId(), "Reviewer" );

					roles.grantPermission( role.getId(), "users.view" );
					users.assignRole( user.getId(), role.getId() );
					users.removeRole( user.getId(), role.getId() );

					expect( auth.getPermissionsFor( userRepo.findById( user.getId() ) ).len() ).toBe( 0 );
				} );

			} );

			describe( "cross-tenant role assignment", function(){

				it( "is refused by the service", function(){
					var firmA = newFirm( "Thirty A" );
					var firmB = newFirm( "Thirty B" );
					var user  = users.createUser( firmA.getId(), "Ada", "ada@client.com", PASSWORD );
					var role  = roles.createRole( firmB.getId(), "Reviewer" );

					expect( function(){
						users.assignRole( user.getId(), role.getId() );
					} ).toThrow( type = "Auth.CrossTenantRoleAssignment" );
				} );

				it( "is refused by the database even when the service is bypassed", function(){
					var firmA = newFirm( "Thirtyone A" );
					var firmB = newFirm( "Thirtyone B" );
					var user  = users.createUser( firmA.getId(), "Ada", "ada@client.com", PASSWORD );
					var role  = roles.createRole( firmB.getId(), "Reviewer" );

					// Straight at the repository, with either firm id: the composite
					// foreign keys require the user AND the role to match the row's firm.
					expect( function(){
						roleRepo.assignRoleToUser( user.getId(), role.getId(), firmA.getId() );
					} ).toThrow( type = "Auth.CrossTenantRoleAssignment" );

					expect( function(){
						roleRepo.assignRoleToUser( user.getId(), role.getId(), firmB.getId() );
					} ).toThrow( type = "Auth.CrossTenantRoleAssignment" );

					expect( users.getRoles( user.getId() ).len() ).toBe( 0 );
				} );

			} );

			describe( "authorisation end to end", function(){

				it( "allows what the user's roles grant and denies the rest", function(){
					var firm = newFirm( "Thirtytwo" );
					roles.seedDefaultRolesForFirm( firm.getId() );

					var user = users.createUser( firm.getId(), "Ed", "ed@client.com", PASSWORD );
					users.assignRole( user.getId(), roles.getRoleBySlugForFirm( "staff", firm.getId() ).getId() );

					var loaded = userRepo.findById( user.getId() );

					expect( auth.can( loaded, "firm.view", firm.getId() ) ).toBeTrue();
					expect( auth.can( loaded, "users.delete", firm.getId() ) ).toBeFalse();
				} );

				it( "denies the same permission on another firm", function(){
					var firmA = newFirm( "Thirtythree A" );
					var firmB = newFirm( "Thirtythree B" );
					roles.seedDefaultRolesForFirm( firmA.getId() );

					var user = users.createUser( firmA.getId(), "Owner", "owner@client.com", PASSWORD );
					users.assignRole( user.getId(), roles.getRoleBySlugForFirm( "owner", firmA.getId() ).getId() );

					var loaded = userRepo.findById( user.getId() );

					expect( auth.can( loaded, "users.delete", firmA.getId() ) ).toBeTrue();
					expect( auth.can( loaded, "users.delete", firmB.getId() ) ).toBeFalse();
				} );

				it( "lets a super admin act on any firm", function(){
					var firm  = newFirm( "Thirtyfour" );
					var admin = newSuperAdmin( "root-five" );

					expect( auth.can( admin, "users.delete", firm.getId() ) ).toBeTrue();
					expect( auth.can( admin, "roles.delete", firm.getId() ) ).toBeTrue();
				} );

				it( "uses the tenant resolved for the request when no firm is given", function(){
					var firm = newFirm( "Thirtyfive" );
					roles.seedDefaultRolesForFirm( firm.getId() );

					var user = users.createUser( firm.getId(), "Ed", "ed@client.com", PASSWORD );
					users.assignRole( user.getId(), roles.getRoleBySlugForFirm( "staff", firm.getId() ).getId() );

					var loaded = userRepo.findById( user.getId() );

					context.setCurrentTenant( firm );

					expect( auth.can( loaded, "firm.view" ) ).toBeTrue();
					expect( auth.can( loaded, "users.delete" ) ).toBeFalse();
				} );

				it( "denies once the user is deactivated", function(){
					var firm = newFirm( "Thirtysix" );
					roles.seedDefaultRolesForFirm( firm.getId() );

					// A second owner: a firm's last active owner cannot be deactivated.
					var keeper = users.createUser( firm.getId(), "Kay", "kay@client.com", PASSWORD );
					users.assignRole( keeper.getId(), roles.getRoleBySlugForFirm( "owner", firm.getId() ).getId() );

					var user = users.createUser( firm.getId(), "Ed", "ed@client.com", PASSWORD );
					users.assignRole( user.getId(), roles.getRoleBySlugForFirm( "owner", firm.getId() ).getId() );
					users.deactivateUser( user.getId() );

					var loaded = userRepo.findById( user.getId() );

					expect( auth.can( loaded, "firm.view", firm.getId() ) ).toBeFalse();
				} );

			} );

			describe( "cascade deletes", function(){

				it( "removes a firm's users, roles and assignments with the firm", function(){
					var firm = newFirm( "Thirtyseven" );
					roles.seedDefaultRolesForFirm( firm.getId() );

					var user = users.createUser( firm.getId(), "Ada", "ada@client.com", PASSWORD );
					users.assignRole( user.getId(), roles.getRoleBySlugForFirm( "owner", firm.getId() ).getId() );

					queryExecute( "DELETE FROM firms WHERE id = :id", { id : firm.getId() } );

					expect( isNull( userRepo.findById( user.getId() ) ) ).toBeTrue();
					expect( roles.getRolesForFirm( firm.getId() ).len() ).toBe( 0 );
					expect( users.getRoles( user.getId() ).len() ).toBe( 0 );
				} );

				it( "removes a user's role assignments when the user goes", function(){
					var firm = newFirm( "Thirtyeight" );
					var user = users.createUser( firm.getId(), "Ada", "ada@client.com", PASSWORD );
					var role = roles.createRole( firm.getId(), "Reviewer" );

					users.assignRole( user.getId(), role.getId() );
					users.deleteUser( user.getId() );

					expect( users.getRoles( user.getId() ).len() ).toBe( 0 );
					// The role itself survives.
					expect( isNull( roles.getRoleById( role.getId() ) ) ).toBeFalse();
				} );

				it( "removes assignments and grants when a role goes", function(){
					var firm = newFirm( "Thirtynine" );
					var user = users.createUser( firm.getId(), "Ada", "ada@client.com", PASSWORD );
					var role = roles.createRole( firm.getId(), "Reviewer" );

					roles.grantPermission( role.getId(), "users.view" );
					users.assignRole( user.getId(), role.getId() );
					roles.deleteRole( role.getId() );

					expect( users.getRoles( user.getId() ).len() ).toBe( 0 );
					// The user and the catalogue survive.
					expect( isNull( userRepo.findById( user.getId() ) ) ).toBeFalse();
					expect( roles.getAllPermissions().len() ).toBeGT( 0 );
				} );

			} );

		} );
	}

	private function newFirm( required string name ){
		return firms.createFirm(
			name = arguments.name,
			slug = PREFIX & firms.slugify( arguments.name ) & "-" & createUUID().left( 8 )
		);
	}

	private function newSuperAdmin( required string handle ){
		return users.createSuperAdmin(
			name     = "Root #arguments.handle#",
			email    = "#PREFIX##arguments.handle#@platform.com",
			password = PASSWORD
		);
	}

	/**
	 * Firm-owned rows go with their firm through ON DELETE CASCADE.
	 * Super admins belong to no firm, so they are removed by address.
	 */
	private function cleanup(){
		queryExecute( "DELETE FROM firms WHERE slug LIKE :prefix", { prefix : PREFIX & "%" } );
		queryExecute(
			"DELETE FROM users WHERE firm_id IS NULL AND email LIKE :prefix",
			{ prefix : PREFIX & "%" }
		);
	}

}
