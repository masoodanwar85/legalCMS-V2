/**
 * The visitor's address keys the password-reset rate limit. Believing the
 * wrong part of X-Forwarded-For lets anyone pick their own address, so what is
 * ignored is pinned down as carefully as what is taken.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	function beforeAll(){
		super.beforeAll();
		variables.addresses = getInstance( "ClientAddress@core" );
	}

	function afterAll(){
		super.afterAll();
	}

	function run(){
		describe( "ClientAddress", function(){

			it( "is off by default: the header is ignored", function(){
				expect( addresses.resolve( peer = "10.0.0.5", forwardedFor = "203.0.113.7", trusted = "" ) ).toBe( "10.0.0.5" );
			} );

			it( "ignores the header when the connection is not from a trusted proxy", function(){
				expect( addresses.resolve( peer = "198.51.100.9", forwardedFor = "203.0.113.7", trusted = "10.0.0.0/8" ) ).toBe( "198.51.100.9" );
			} );

			it( "takes the forwarded address from a trusted proxy", function(){
				expect( addresses.resolve( peer = "10.0.0.5", forwardedFor = "203.0.113.7", trusted = "10.0.0.0/8" ) ).toBe( "203.0.113.7" );
			} );

			it( "walks back through a chain of trusted proxies", function(){
				expect( addresses.resolve( peer = "10.0.0.5", forwardedFor = "203.0.113.7, 172.16.0.2, 10.1.2.3", trusted = "10.0.0.0/8, 172.16.0.0/12" ) ).toBe( "203.0.113.7" );
			} );

			it( "never takes the left-most entries the visitor wrote", function(){
				expect( addresses.resolve( peer = "10.0.0.5", forwardedFor = "1.1.1.1, 2.2.2.2, 203.0.113.7", trusted = "10.0.0.0/8" ) ).toBe( "203.0.113.7" );
			} );

			it( "falls back to the connection's address for a garbage header", function(){
				expect( addresses.resolve( peer = "10.0.0.5", forwardedFor = "not-an-ip", trusted = "10.0.0.0/8" ) ).toBe( "10.0.0.5" );
				expect( addresses.resolve( peer = "10.0.0.5", forwardedFor = "", trusted = "10.0.0.0/8" ) ).toBe( "10.0.0.5" );
				expect( addresses.resolve( peer = "10.0.0.5", forwardedFor = "999.1.1.1", trusted = "10.0.0.0/8" ) ).toBe( "10.0.0.5" );
			} );

			it( "never looks a hostname up, in the header or the setting", function(){
				expect( addresses.resolve( peer = "10.0.0.5", forwardedFor = "localhost", trusted = "10.0.0.0/8" ) ).toBe( "10.0.0.5" );
				expect( addresses.resolve( peer = "10.0.0.5", forwardedFor = ".:", trusted = "10.0.0.0/8" ) ).toBe( "10.0.0.5" );
				expect( addresses.resolve( peer = "10.0.0.5", forwardedFor = "..cafe:beef", trusted = "10.0.0.0/8" ) ).toBe( "10.0.0.5" );
				expect( addresses.resolve( peer = "127.0.0.1", forwardedFor = "203.0.113.7", trusted = "localhost" ) ).toBe( "127.0.0.1" );
			} );

			it( "matches CIDR boundaries exactly", function(){
				expect( addresses.resolve( peer = "192.168.1.255", forwardedFor = "203.0.113.7", trusted = "192.168.1.0/24" ) ).toBe( "203.0.113.7" );
				expect( addresses.resolve( peer = "192.168.2.0", forwardedFor = "203.0.113.7", trusted = "192.168.1.0/24" ) ).toBe( "192.168.2.0" );
				expect( addresses.resolve( peer = "10.0.0.5", forwardedFor = "203.0.113.7", trusted = "10.0.0.5" ) ).toBe( "203.0.113.7" );
			} );

			it( "leaves out a malformed entry in the setting rather than trusting more", function(){
				expect( addresses.resolve( peer = "10.0.0.5", forwardedFor = "203.0.113.7", trusted = "10.0.0.0/99, junk" ) ).toBe( "10.0.0.5" );
				expect( addresses.resolve( peer = "10.0.0.5", forwardedFor = "203.0.113.7", trusted = "10.0.0.0/, 10.0.0.0/8/8" ) ).toBe( "10.0.0.5" );
			} );

			it( "handles IPv6 proxies and visitors", function(){
				expect( addresses.resolve( peer = "::1", forwardedFor = "2001:db8::7", trusted = "::1" ) ).toBe( "2001:db8::7" );
				expect( addresses.resolve( peer = "2001:db8:1::5", forwardedFor = "2001:db8:2::7", trusted = "2001:db8:1::/48" ) ).toBe( "2001:db8:2::7" );
				expect( addresses.resolve( peer = "2001:db8:9::5", forwardedFor = "2001:db8:2::7", trusted = "2001:db8:1::/48" ) ).toBe( "2001:db8:9::5" );
			} );

			it( "returns the furthest hop when every hop is a proxy", function(){
				expect( addresses.resolve( peer = "10.0.0.5", forwardedFor = "10.0.0.9, 10.0.0.8", trusted = "10.0.0.0/8" ) ).toBe( "10.0.0.9" );
			} );

		} );
	}

}
