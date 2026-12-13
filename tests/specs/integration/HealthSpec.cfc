/**
 * The API answers on its versioned path with the standard envelope, and the
 * firm it reports is the one the request's host belongs to and no other.
 *
 * The firm cases need migrations: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-health-";

	function beforeAll(){
		super.beforeAll();
		variables.service = getInstance( "FirmService@core" );
		cleanup();
	}

	function afterAll(){
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "GET /api/v1/health", function(){
			beforeEach( function( currentSpec ){
				setup();
				getInstance( "TenantContext@core" ).clear();
			} );

			it( "answers with the data envelope and no error key", function(){
				var event = get( "/api/v1/health" );
				var body  = deserializeJSON( event.getRenderedContent() );

				expect( event.getStatusCode() ).toBe( 200 );
				expect( body ).toHaveKey( "data" );
				expect( body ).toHaveKey( "meta" );
				expect( body ).notToHaveKey( "error" );
				expect( body.data.status ).toBe( "ok" );
			} );

			it( "reports no firm on a host that belongs to none", function(){
				var body = healthOn( "#PREFIX#nobody.test" );

				expect( body.data ).notToHaveKey( "firm" );
			} );

			it( "reports firm A on firm A's host and never firm B", function(){
				var firmA = seedFirm( "Health A", "#PREFIX#a.test" );
				var firmB = seedFirm( "Health B", "#PREFIX#b.test" );

				var onA = healthOn( "#PREFIX#a.test" );
				var onB = healthOn( "#PREFIX#b.test" );

				expect( onA.data.firm.slug ).toBe( firmA.getSlug() );
				expect( onA.data.firm.slug ).notToBe( firmB.getSlug() );
				expect( onB.data.firm.slug ).toBe( firmB.getSlug() );
			} );
		} );
	}

	private struct function healthOn( required string host ){
		setup();
		getInstance( "TenantContext@core" ).clear();
		var event = get( route = "/api/v1/health", headers = { "Host" : arguments.host } );
		return deserializeJSON( event.getRenderedContent() );
	}

	private function seedFirm( required string name, required string domain ){
		var firm = service.createFirm( name = arguments.name, slug = PREFIX & lCase( listLast( arguments.name, " " ) ) );
		service.addDomain( firmId = firm.getId(), domain = arguments.domain, isPrimary = true );
		return firm;
	}

	private function cleanup(){
		queryExecute( "DELETE FROM firms WHERE slug LIKE :prefix", { prefix : PREFIX & "%" } );
	}

}
