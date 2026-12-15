/**
 * The Group 1 requirements end-to-end against a real MySQL schema.
 *
 * These specs exist because the unit specs deliberately stub the database, and
 * the most important guarantees in this design — a domain belonging to exactly
 * one firm, one primary domain per firm, one value per (firm, key) — are
 * enforced by indexes, not by CFML. Stubbing those away would test nothing.
 *
 * Requires migrations to have run against the configured datasource:
 *
 *     box migrate up
 *
 * Every row created here uses the `zzt-` prefix and is removed afterwards.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-";

	function beforeAll(){
		super.beforeAll();
		variables.service      = getInstance( "FirmService@core" );
		variables.firmRepo     = getInstance( "FirmRepository@core" );
		variables.domainRepo   = getInstance( "FirmDomainRepository@core" );
		variables.settingsRepo = getInstance( "FirmSettingsRepository@core" );
		cleanup();
	}

	function afterAll(){
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "Tenancy persistence", function(){

			afterEach( function(){
				cleanup();
			} );

			describe( "creating a firm", function(){

				it( "round-trips a firm through the database", function(){
					var created = newFirm( "Client One" );

					expect( created.getId() ).toBeGT( 0 );

					var loaded = firmRepo.findById( created.getId() );

					expect( isNull( loaded ) ).toBeFalse();
					expect( loaded.getName() ).toBe( "Client One" );
					expect( loaded.getSlug() ).toBe( created.getSlug() );
					expect( loaded.getStatus() ).toBe( "active" );
					expect( loaded.getTimezone() ).toBe( "Australia/Sydney" );
					expect( loaded.getVersion() ).toBe( 1 );
					expect( loaded.isActive() ).toBeTrue();
					expect( isNull( loaded.getCreatedAt() ) ).toBeFalse();
				} );

				it( "is findable by slug", function(){
					var created = newFirm( "Client Two" );
					var loaded  = firmRepo.findBySlug( created.getSlug() );

					expect( isNull( loaded ) ).toBeFalse();
					expect( loaded.getId() ).toBe( created.getId() );
				} );

				it( "returns null for an id that does not exist", function(){
					expect( isNull( firmRepo.findById( 987654321 ) ) ).toBeTrue();
				} );

				it( "refuses a duplicate slug at the database level", function(){
					var created = newFirm( "Client Three" );

					// Bypasses the service's pre-check, so this is the unique index talking.
					expect( function(){
						firmRepo.create(
							getInstance( "Firm@core" )
								.setName( "Impostor" )
								.setSlug( created.getSlug() )
						);
					} ).toThrow( type = "Tenancy.SlugAlreadyTaken" );
				} );

			} );

			describe( "assigning domains", function(){

				it( "attaches multiple domains to one firm", function(){
					var firm = newFirm( "Client Four" );

					service.addDomain( firm.getId(), "#PREFIX#four.com" );
					service.addDomain( firm.getId(), "www.#PREFIX#four.com" );

					var domains = service.getDomains( firm.getId() );

					expect( domains.len() ).toBe( 2 );
					expect( domains.map( ( d ) => d.getDomain() ) ).toInclude( "#PREFIX#four.com" );
					expect( domains.map( ( d ) => d.getDomain() ) ).toInclude( "www.#PREFIX#four.com" );
				} );

				it( "marks the first domain primary and the rest secondary", function(){
					var firm = newFirm( "Client Five" );

					service.addDomain( firm.getId(), "#PREFIX#five.com" );
					service.addDomain( firm.getId(), "www.#PREFIX#five.com" );

					var primary = domainRepo.findPrimaryForFirm( firm.getId() );

					expect( isNull( primary ) ).toBeFalse();
					expect( primary.getDomain() ).toBe( "#PREFIX#five.com" );
				} );

				it( "keeps only one primary domain per firm when promoting another", function(){
					var firm = newFirm( "Client Six" );

					service.addDomain( firm.getId(), "#PREFIX#six.com" );
					service.addDomain( firm.getId(), "www.#PREFIX#six.com" );

					service.makeDomainPrimary( firm.getId(), "www.#PREFIX#six.com" );

					var domains = service.getDomains( firm.getId() );
					var primaries = domains.filter( ( d ) => d.getIsPrimary() );

					expect( primaries.len() ).toBe( 1 );
					expect( primaries[ 1 ].getDomain() ).toBe( "www.#PREFIX#six.com" );
				} );

				it( "removes a firm's domains when the firm is deleted", function(){
					var firm = newFirm( "Client Seven" );
					service.addDomain( firm.getId(), "#PREFIX#seven.com" );

					queryExecute( "DELETE FROM firms WHERE id = :id", { id : firm.getId() } );

					expect( isNull( domainRepo.findByDomain( "#PREFIX#seven.com" ) ) ).toBeTrue();
				} );

			} );

			describe( "preventing duplicate domain ownership", function(){

				it( "refuses to give one domain to a second firm", function(){
					var firmA = newFirm( "Client Eight A" );
					var firmB = newFirm( "Client Eight B" );

					service.addDomain( firmA.getId(), "#PREFIX#eight.com" );

					expect( function(){
						service.addDomain( firmB.getId(), "#PREFIX#eight.com" );
					} ).toThrow( type = "Tenancy.DomainAlreadyAssigned" );

					// Ownership is unchanged.
					expect( domainRepo.findByDomain( "#PREFIX#eight.com" ).getFirmId() ).toBe( firmA.getId() );
				} );

				it( "enforces exclusivity in the database, not only in the service", function(){
					var firmA = newFirm( "Client Nine A" );
					var firmB = newFirm( "Client Nine B" );

					service.addDomain( firmA.getId(), "#PREFIX#nine.com" );

					// Straight at the repository, skipping the service's pre-check.
					expect( function(){
						domainRepo.create(
							getInstance( "FirmDomain@core" )
								.setFirmId( firmB.getId() )
								.setDomain( "#PREFIX#nine.com" )
						);
					} ).toThrow( type = "Tenancy.DomainAlreadyAssigned" );
				} );

				it( "refuses the same domain twice on the same firm", function(){
					var firm = newFirm( "Client Ten" );

					service.addDomain( firm.getId(), "#PREFIX#ten.com" );

					expect( function(){
						service.addDomain( firm.getId(), "#PREFIX#ten.com" );
					} ).toThrow( type = "Tenancy.DomainAlreadyAssigned" );
				} );

			} );

			describe( "saving firm settings", function(){

				it( "stores and reads back a value", function(){
					var firm = newFirm( "Client Eleven" );

					service.setSetting( firm.getId(), "seo.defaultTitle", "Client Eleven" );

					expect( service.getSetting( firm.getId(), "seo.defaultTitle" ) ).toBe( "Client Eleven" );
				} );

				it( "overwrites rather than duplicating an existing key", function(){
					var firm = newFirm( "Client Twelve" );

					service.setSetting( firm.getId(), "seo.defaultTitle", "First" );
					service.setSetting( firm.getId(), "seo.defaultTitle", "Second" );

					expect( service.getSetting( firm.getId(), "seo.defaultTitle" ) ).toBe( "Second" );
					expect( service.getSettings( firm.getId() ).count() ).toBe( 1 );
				} );

				it( "keeps each firm's settings separate", function(){
					var firmA = newFirm( "Client Thirteen A" );
					var firmB = newFirm( "Client Thirteen B" );

					service.setSetting( firmA.getId(), "theme", "alpha" );
					service.setSetting( firmB.getId(), "theme", "beta" );

					expect( service.getSetting( firmA.getId(), "theme" ) ).toBe( "alpha" );
					expect( service.getSetting( firmB.getId(), "theme" ) ).toBe( "beta" );
				} );

				it( "returns the default for a key that was never set", function(){
					var firm = newFirm( "Client Fourteen" );

					expect( service.getSetting( firm.getId(), "nope", "fallback" ) ).toBe( "fallback" );
				} );

				it( "returns every setting for a firm in one struct", function(){
					var firm = newFirm( "Client Fifteen" );

					service.setSetting( firm.getId(), "a", "1" );
					service.setSetting( firm.getId(), "b", "2" );

					var all = service.getSettings( firm.getId() );

					expect( all ).toHaveKey( "a" );
					expect( all ).toHaveKey( "b" );
					expect( all.a ).toBe( "1" );
				} );

				it( "removes a firm's settings when the firm is deleted", function(){
					var firm = newFirm( "Client Sixteen" );
					service.setSetting( firm.getId(), "theme", "alpha" );

					queryExecute( "DELETE FROM firms WHERE id = :id", { id : firm.getId() } );

					expect( settingsRepo.getAllForFirm( firm.getId() ).isEmpty() ).toBeTrue();
				} );

			} );

			describe( "resolving a firm from a domain", function(){

				it( "finds the active firm behind an active domain", function(){
					var firm = newFirm( "Client Seventeen" );
					service.addDomain( firm.getId(), "#PREFIX#seventeen.com" );

					var resolved = firmRepo.findActiveByDomain( "#PREFIX#seventeen.com" );

					expect( isNull( resolved ) ).toBeFalse();
					expect( resolved.getId() ).toBe( firm.getId() );
				} );

				it( "returns null for an unknown domain", function(){
					expect( isNull( firmRepo.findActiveByDomain( "#PREFIX#nobody.com" ) ) ).toBeTrue();
				} );

				it( "will not resolve a deactivated domain", function(){
					var firm   = newFirm( "Client Eighteen" );
					var domain = service.addDomain( firm.getId(), "#PREFIX#eighteen.com" );

					domainRepo.setActive( domain.getId(), false );

					expect( isNull( firmRepo.findActiveByDomain( "#PREFIX#eighteen.com" ) ) ).toBeTrue();
				} );

				it( "will not resolve a domain belonging to an inactive firm", function(){
					var firm = newFirm( "Client Nineteen" );
					service.addDomain( firm.getId(), "#PREFIX#nineteen.com" );

					firmRepo.update( firm.setStatus( "inactive" ) );

					expect( isNull( firmRepo.findActiveByDomain( "#PREFIX#nineteen.com" ) ) ).toBeTrue();
				} );

			} );

			describe( "TenantResolver against the real schema", function(){

				it( "resolves a live domain to its firm", function(){
					var firm = newFirm( "Client Twenty" );
					service.addDomain( firm.getId(), "#PREFIX#twenty.com" );

					var resolver = getInstance( "TenantResolver@core" );
					var resolved = resolver.resolveByDomain( "HTTPS://#PREFIX#twenty.com:8080/some/path" );

					expect( isNull( resolved ) ).toBeFalse();
					expect( resolved.getId() ).toBe( firm.getId() );
				} );

				it( "returns null for an unknown domain", function(){
					var resolver = getInstance( "TenantResolver@core" );

					expect( isNull( resolver.resolveByDomain( "#PREFIX#unknown.example" ) ) ).toBeTrue();
				} );

			} );

		} );
	}

	/**
	 * Create a firm whose slug carries the test prefix, so cleanup can find it.
	 */
	private function newFirm( required string name ){
		return service.createFirm(
			name = arguments.name,
			slug = PREFIX & service.slugify( arguments.name ) & "-" & createUUID().left( 8 )
		);
	}

	/**
	 * Remove every row this spec could have created.
	 * Domains and settings go with the firm through ON DELETE CASCADE.
	 */
	private function cleanup(){
		queryExecute( "DELETE FROM firms WHERE slug LIKE :prefix", { prefix : PREFIX & "%" } );
	}

}
