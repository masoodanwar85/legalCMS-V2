/**
 * Without SMTP, development logs a message and every other environment
 * refuses, so a reset link never lands in a production log.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	function beforeAll(){
		super.beforeAll();
		variables.mail     = getInstance( "MailService@core" );
		variables.settings = getInstance( "coldbox:moduleSettings:core" );
		variables.saved    = duplicate( settings.mail );
	}

	function afterAll(){
		settings.mail = saved;
		super.afterAll();
	}

	function run(){
		describe( "MailService without SMTP", function(){

			beforeEach( function(){
				settings.mail = duplicate( saved );
				settings.mail.host = "";
			} );

			it( "logs instead of sending in development", function(){
				settings.mail.environment = "development";

				expect( mail.isConfigured() ).toBeFalse();
				expect( mail.send( "a@b.test", "Subject", "Body" ) ).toBe( "logged" );
			} );

			it( "refuses anywhere else", function(){
				settings.mail.environment = "production";

				expect( () => mail.send( "a@b.test", "Subject", "Body" ) ).toThrow( "Mail.NotConfigured" );
			} );

			it( "says beforehand whether it would accept a message", function(){
				settings.mail.environment = "development";
				expect( mail.canSend() ).toBeTrue();

				settings.mail.environment = "production";
				expect( mail.canSend() ).toBeFalse();
			} );

		} );
	}

}
