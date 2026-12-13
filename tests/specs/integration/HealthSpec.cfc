/**
 * The API answers on its versioned path with the standard envelope.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	function run(){
		describe( "GET /api/v1/health", function(){
			beforeEach( function( currentSpec ){
				setup();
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
		} );
	}

}
