/**
 * Outgoing email, over SMTP with `cfmail`. The first thing that needs it is
 * "forgot password"; anything else that sends mail comes through here so
 * there is one place that knows the server and one place to test.
 *
 * Settings, from the environment (see docs/setup.md):
 *
 *   SMTP_HOST, SMTP_PORT (587), SMTP_USERNAME, SMTP_PASSWORD,
 *   SMTP_TLS (true: STARTTLS), SMTP_SSL (false: TLS from the first byte, port 465),
 *   MAIL_FROM  the sender, e.g. "LegalCMS <no-reply@example.com>"
 *
 * With no SMTP_HOST the message is not sent. In development it is written to
 * the log instead, so a reset link can be followed locally; anywhere else
 * that is refused, because a link in a production log is a credential in a
 * log file.
 */
component singleton {

	property name="settings" inject="coldbox:moduleSettings:core";
	property name="log"      inject="logbox:logger:{this}";

	boolean function isConfigured(){
		return len( setting( "host" ) ) && len( setting( "from" ) );
	}

	/**
	 * @return "sent", or "logged" in development without SMTP.
	 * @throws Mail.NotConfigured outside development without SMTP.
	 * @throws Mail.SendFailed    when the SMTP server refuses it.
	 */
	string function send( required string to, required string subject, required string body ){
		if ( !isConfigured() ) {
			if ( setting( "environment" ) == "development" ) {
				log.info( "Mail not sent (no SMTP_HOST). To: #arguments.to# | Subject: #arguments.subject##chr( 10 )##arguments.body#" );
				return "logged";
			}

			throw( type = "Mail.NotConfigured", message = "Email cannot be sent: SMTP is not configured on this server." );
		}

		try {
			cfmail(
				to       = arguments.to,
				from     = setting( "from" ),
				subject  = arguments.subject,
				type     = "text",
				charset  = "utf-8",
				server   = setting( "host" ),
				port     = val( setting( "port" ) ) ? val( setting( "port" ) ) : 587,
				username = setting( "username" ),
				password = setting( "password" ),
				useTLS   = setting( "tls" ) == "true",
				useSSL   = setting( "ssl" ) == "true",
				spoolEnable = false,
				timeout  = 30
			) {
				writeOutput( arguments.body );
			}
		} catch ( any e ) {
			log.error( "Mail to [#arguments.to#] failed: #e.message#" );
			throw( type = "Mail.SendFailed", message = "The email could not be sent." );
		}

		return "sent";
	}

	private string function setting( required string name ){
		var mail = structKeyExists( variables.settings, "mail" ) ? variables.settings.mail : {};

		return structKeyExists( mail, arguments.name ) ? trim( mail[ arguments.name ] ) : "";
	}

}
