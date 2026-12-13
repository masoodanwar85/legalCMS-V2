/**
 * Requirement 7 at the request level, plus requirement 6's unknown-domain case.
 *
 * Drives the real registered interceptor against real rows, so this covers the
 * whole documented flow in one pass:
 *
 *   Request → resolve domain → find firm → TenantContext → execute request
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-int-";

	function beforeAll(){
		super.beforeAll();
		variables.service       = getInstance( "FirmService@core" );
		variables.tenantContext = getInstance( "TenantContext@core" );
		variables.interceptor   = getController()
			.getInterceptorService()
			// ColdBox registers a module's interceptors as `<name>@<module>`.
			.getInterceptor( "TenantInterceptor@core" );
		cleanup();
	}

	function afterAll(){
		cleanup();
		tenantContext.clear();
		super.afterAll();
	}

	function run(){
		describe( "TenantInterceptor", function(){

			beforeEach( function(){
				setup();
				tenantContext.clear();
			} );

			afterEach( function(){
				tenantContext.clear();
				cleanup();
			} );

			it( "puts the right firm into TenantContext for a known host", function(){
				var firm = seedFirm( "Alpha", "#PREFIX#alpha.com" );
				var prc  = {};

				interceptor.preProcess(
					event         = hostEvent( "#PREFIX#alpha.com" ),
					interceptData = {},
					rc            = {},
					prc           = prc
				);

				expect( tenantContext.hasCurrentTenant() ).toBeTrue();
				expect( tenantContext.getCurrentTenantId() ).toBe( firm.getId() );
				expect( tenantContext.getCurrentTenant().getName() ).toBe( "Alpha" );
			} );

			it( "also exposes the firm on prc for views and handlers", function(){
				var firm = seedFirm( "Bravo", "#PREFIX#bravo.com" );
				var prc  = {};

				interceptor.preProcess(
					event         = hostEvent( "#PREFIX#bravo.com" ),
					interceptData = {},
					rc            = {},
					prc           = prc
				);

				expect( prc ).toHaveKey( "currentFirm" );
				expect( prc.currentFirm.getId() ).toBe( firm.getId() );
			} );

			it( "resolves through a port and mixed case, as a real Host header arrives", function(){
				var firm = seedFirm( "Charlie", "#PREFIX#charlie.com" );
				var prc  = {};

				interceptor.preProcess(
					event         = hostEvent( "#uCase( PREFIX )#CHARLIE.com:8080" ),
					interceptData = {},
					rc            = {},
					prc           = prc
				);

				expect( tenantContext.getCurrentTenantId() ).toBe( firm.getId() );
			} );

			it( "picks the right tenant when several firms exist", function(){
				var alpha = seedFirm( "Alpha", "#PREFIX#alpha.com" );
				var bravo = seedFirm( "Bravo", "#PREFIX#bravo.com" );
				var prc   = {};

				interceptor.preProcess(
					event         = hostEvent( "#PREFIX#bravo.com" ),
					interceptData = {},
					rc            = {},
					prc           = prc
				);

				expect( tenantContext.getCurrentTenantId() ).toBe( bravo.getId() );
				expect( tenantContext.getCurrentTenantId() ).notToBe( alpha.getId() );
			} );

			it( "leaves the context empty for an unknown host, without failing the request", function(){
				var prc = {};

				interceptor.preProcess(
					event         = hostEvent( "#PREFIX#nobody.example" ),
					interceptData = {},
					rc            = {},
					prc           = prc
				);

				expect( tenantContext.hasCurrentTenant() ).toBeFalse();
				expect( prc ).notToHaveKey( "currentFirm" );
			} );

			it( "reports the missing tenant clearly when something asks for one", function(){
				interceptor.preProcess(
					event         = hostEvent( "#PREFIX#nobody.example" ),
					interceptData = {},
					rc            = {},
					prc           = {}
				);

				expect( function(){
					tenantContext.getCurrentTenant();
				} ).toThrow( type = "Tenancy.NoCurrentTenant" );
			} );

			it( "clears a previous request's tenant before resolving", function(){
				var alpha = seedFirm( "Alpha", "#PREFIX#alpha.com" );

				// Pretend a prior request on this thread left its tenant behind.
				tenantContext.setCurrentTenant( alpha );

				interceptor.preProcess(
					event         = hostEvent( "#PREFIX#nobody.example" ),
					interceptData = {},
					rc            = {},
					prc           = {}
				);

				expect( tenantContext.hasCurrentTenant() ).toBeFalse();
			} );

			it( "stops resolving a firm once it is deactivated", function(){
				var firm = seedFirm( "Delta", "#PREFIX#delta.com" );

				getInstance( "FirmRepository@core" ).update( firm.setStatus( "inactive" ) );

				interceptor.preProcess(
					event         = hostEvent( "#PREFIX#delta.com" ),
					interceptData = {},
					rc            = {},
					prc           = {}
				);

				expect( tenantContext.hasCurrentTenant() ).toBeFalse();
			} );

		} );
	}

	/**
	 * A stand-in for the ColdBox request context that reports one Host header.
	 */
	private function hostEvent( required string host ){
		return createStub().$( "getHTTPHeader", arguments.host );
	}

	private function seedFirm( required string name, required string domain ){
		var firm = service.createFirm(
			name = arguments.name,
			slug = PREFIX & service.slugify( arguments.name ) & "-" & createUUID().left( 8 )
		);

		service.addDomain( firm.getId(), arguments.domain );

		return firm;
	}

	private function cleanup(){
		queryExecute( "DELETE FROM firms WHERE slug LIKE :prefix", { prefix : PREFIX & "%" } );
	}

}
