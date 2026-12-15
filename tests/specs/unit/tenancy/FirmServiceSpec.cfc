/**
 * Requirements 1-4 at the service layer: creating a firm, assigning domains,
 * refusing a domain that already belongs to someone, and saving settings.
 *
 * Repositories are stubbed, so what is under test here is the service's own
 * validation and orchestration. The database constraints that back the same
 * rules are verified in the integration specs.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	function beforeAll(){
		super.beforeAll();
	}

	function afterAll(){
		super.afterAll();
	}

	function run(){
		describe( "FirmService", function(){

			beforeEach( function(){
				variables.firmRepo     = createStub();
				variables.domainRepo   = createStub();
				variables.settingsRepo = createStub();

				// Default world: nothing exists yet.
				firmRepo.$( "existsBySlug", false );
				firmRepo.$( "create" );
				domainRepo.$( "existsByDomain", false );
				domainRepo.$( "findByFirmId", [] );
				domainRepo.$( "findPrimaryForFirm" );

				variables.service = createMock( "core.models.tenancy.FirmService" )
					.setFirmRepository( firmRepo )
					.setFirmDomainRepository( domainRepo )
					.setFirmSettingsRepository( settingsRepo )
					.setDomainNormalizer( getInstance( "DomainNormalizer@core" ) )
					.setSlugifier( getInstance( "Slugifier@core" ) )
					.setWirebox( getWireBox() );
			} );

			describe( "creating a firm", function(){

				it( "persists a firm with the supplied values", function(){
					firmRepo.$( "create", makeFirm( 1, "Client One", "client-one" ) );

					var firm = service.createFirm(
						name     = "Client One",
						slug     = "client-one",
						timezone = "Europe/London",
						locale   = "en_GB"
					);

					expect( firm.getId() ).toBe( 1 );

					var persisted = firmRepo.$callLog().create[ 1 ][ 1 ];
					expect( persisted.getName() ).toBe( "Client One" );
					expect( persisted.getSlug() ).toBe( "client-one" );
					expect( persisted.getTimezone() ).toBe( "Europe/London" );
					expect( persisted.getLocale() ).toBe( "en_GB" );
					expect( persisted.getStatus() ).toBe( "active" );
				} );

				it( "derives a slug from the name when none is given", function(){
					firmRepo.$( "create", makeFirm( 1, "Client One Ltd.", "client-one-ltd" ) );

					service.createFirm( name = "Client One Ltd." );

					expect( firmRepo.$callLog().create[ 1 ][ 1 ].getSlug() ).toBe( "client-one-ltd" );
				} );

				it( "defaults to an active firm in Sydney time and Australian English", function(){
					firmRepo.$( "create", makeFirm( 1, "Client", "client" ) );

					service.createFirm( name = "Client" );

					var persisted = firmRepo.$callLog().create[ 1 ][ 1 ];
					expect( persisted.getStatus() ).toBe( "active" );
					expect( persisted.getTimezone() ).toBe( "Australia/Sydney" );
					expect( persisted.getLocale() ).toBe( "en_AU" );
				} );

				it( "rejects a firm with no name", function(){
					expect( function(){
						service.createFirm( name = "   " );
					} ).toThrow( type = "Tenancy.InvalidFirm" );
				} );

				it( "rejects an unknown status", function(){
					expect( function(){
						service.createFirm( name = "Client", status = "archived" );
					} ).toThrow( type = "Tenancy.InvalidFirm" );
				} );

				it( "rejects a name that yields no usable slug", function(){
					expect( function(){
						service.createFirm( name = "!!!" );
					} ).toThrow( type = "Tenancy.InvalidFirm" );
				} );

				it( "refuses to reuse a slug", function(){
					firmRepo.$( "existsBySlug", true );

					expect( function(){
						service.createFirm( name = "Client One" );
					} ).toThrow( type = "Tenancy.SlugAlreadyTaken" );
				} );

			} );

			describe( "assigning domains", function(){

				beforeEach( function(){
					firmRepo.$( "findById", makeFirm( 5, "Client One", "client-one" ) );
					domainRepo.$( "create" );
				} );

				it( "attaches a normalised domain to the firm", function(){
					domainRepo.$( "create", makeDomain( 1, 5, "client.com", true ) );

					service.addDomain( firmId = 5, domain = "  HTTPS://Client.COM:443/  " );

					var persisted = domainRepo.$callLog().create[ 1 ][ 1 ];
					expect( persisted.getDomain() ).toBe( "client.com" );
					expect( persisted.getFirmId() ).toBe( 5 );
					expect( persisted.getIsActive() ).toBeTrue();
				} );

				it( "makes the firm's first domain primary automatically", function(){
					domainRepo.$( "create", makeDomain( 1, 5, "client.com", true ) );

					service.addDomain( firmId = 5, domain = "client.com" );

					expect( domainRepo.$callLog().create[ 1 ][ 1 ].getIsPrimary() ).toBeTrue();
				} );

				it( "leaves later domains secondary", function(){
					domainRepo.$( "findByFirmId", [ makeDomain( 1, 5, "client.com", true ) ] );
					domainRepo.$( "create", makeDomain( 2, 5, "www.client.com", false ) );

					service.addDomain( firmId = 5, domain = "www.client.com" );

					expect( domainRepo.$callLog().create[ 1 ][ 1 ].getIsPrimary() ).toBeFalse();
				} );

				it( "treats www and the bare domain as two separate domains", function(){
					domainRepo.$( "findByFirmId", [ makeDomain( 1, 5, "client.com", true ) ] );
					domainRepo.$( "create", makeDomain( 2, 5, "www.client.com", false ) );

					service.addDomain( firmId = 5, domain = "www.client.com" );

					expect( domainRepo.$callLog().create[ 1 ][ 1 ].getDomain() ).toBe( "www.client.com" );
				} );

				it( "demotes the previous primary before promoting a new one", function(){
					domainRepo.$( "findByFirmId", [ makeDomain( 1, 5, "client.com", true ) ] );
					domainRepo.$( "findPrimaryForFirm", makeDomain( 1, 5, "client.com", true ) );
					domainRepo.$( "setPrimaryFlag" );
					domainRepo.$( "create", makeDomain( 2, 5, "new.client.com", true ) );

					service.addDomain( firmId = 5, domain = "new.client.com", isPrimary = true );

					expect( domainRepo.$count( "setPrimaryFlag" ) ).toBe( 1 );
					expect( domainRepo.$callLog().setPrimaryFlag[ 1 ][ 2 ] ).toBeFalse();
				} );

				it( "rejects an unusable hostname", function(){
					expect( function(){
						service.addDomain( firmId = 5, domain = "not a domain" );
					} ).toThrow( type = "Tenancy.InvalidDomain" );
				} );

				it( "rejects a domain for a firm that does not exist", function(){
					firmRepo.$( "findById" );

					expect( function(){
						service.addDomain( firmId = 999, domain = "client.com" );
					} ).toThrow( type = "Tenancy.FirmNotFound" );
				} );

			} );

			describe( "preventing duplicate domain ownership", function(){

				it( "refuses a domain that already belongs to a firm", function(){
					firmRepo.$( "findById", makeFirm( 6, "Client Two", "client-two" ) );
					domainRepo.$( "existsByDomain", true );
					domainRepo.$( "create" );

					expect( function(){
						service.addDomain( firmId = 6, domain = "client.com" );
					} ).toThrow( type = "Tenancy.DomainAlreadyAssigned" );

					// The write must never be attempted.
					expect( domainRepo.$count( "create" ) ).toBe( 0 );
				} );

				it( "detects the duplicate after normalisation, not before", function(){
					firmRepo.$( "findById", makeFirm( 6, "Client Two", "client-two" ) );
					domainRepo.$( "existsByDomain", true );

					expect( function(){
						service.addDomain( firmId = 6, domain = "HTTPS://Client.com:8080/x" );
					} ).toThrow( type = "Tenancy.DomainAlreadyAssigned" );

					expect( domainRepo.$callLog().existsByDomain[ 1 ][ 1 ] ).toBe( "client.com" );
				} );

			} );

			describe( "saving firm settings", function(){

				beforeEach( function(){
					firmRepo.$( "findById", makeFirm( 5, "Client One", "client-one" ) );
				} );

				it( "writes a setting for the firm", function(){
					settingsRepo.$( "put", makeSetting( 1, 5, "seo.title", "Client One" ) );

					var setting = service.setSetting( 5, "seo.title", "Client One" );

					expect( setting.getSettingKey() ).toBe( "seo.title" );
					expect( setting.getSettingValue() ).toBe( "Client One" );

					var call = settingsRepo.$callLog().put[ 1 ];
					expect( call[ 1 ] ).toBe( 5 );
					expect( call[ 2 ] ).toBe( "seo.title" );
					expect( call[ 3 ] ).toBe( "Client One" );
				} );

				it( "trims the key before storing it", function(){
					settingsRepo.$( "put", makeSetting( 1, 5, "seo.title", "x" ) );

					service.setSetting( 5, "  seo.title  ", "x" );

					expect( settingsRepo.$callLog().put[ 1 ][ 2 ] ).toBe( "seo.title" );
				} );

				it( "rejects an empty key", function(){
					expect( function(){
						service.setSetting( 5, "   ", "x" );
					} ).toThrow( type = "Tenancy.InvalidSetting" );
				} );

				it( "rejects settings for a firm that does not exist", function(){
					firmRepo.$( "findById" );

					expect( function(){
						service.setSetting( 999, "seo.title", "x" );
					} ).toThrow( type = "Tenancy.FirmNotFound" );
				} );

				it( "returns the default when a key is not set", function(){
					settingsRepo.$( "getValue", "fallback" );

					expect( service.getSetting( 5, "missing.key", "fallback" ) ).toBe( "fallback" );
				} );

			} );

		} );
	}

	private function makeFirm( required numeric id, required string name, required string slug ){
		return getInstance( "Firm@core" )
			.setId( arguments.id )
			.setName( arguments.name )
			.setSlug( arguments.slug );
	}

	private function makeDomain(
		required numeric id,
		required numeric firmId,
		required string domain,
		required boolean isPrimary
	){
		return getInstance( "FirmDomain@core" )
			.setId( arguments.id )
			.setFirmId( arguments.firmId )
			.setDomain( arguments.domain )
			.setIsPrimary( arguments.isPrimary )
			.setIsActive( true );
	}

	private function makeSetting(
		required numeric id,
		required numeric firmId,
		required string key,
		required string value
	){
		return getInstance( "FirmSetting@core" )
			.setId( arguments.id )
			.setFirmId( arguments.firmId )
			.setSettingKey( arguments.key )
			.setSettingValue( arguments.value );
	}

}
