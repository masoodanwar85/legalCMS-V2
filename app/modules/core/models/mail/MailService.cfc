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

	/** Would `send()` accept a message: SMTP is set up, or this is development, where it is logged. */
	boolean function canSend(){
		return isConfigured() || setting( "environment" ) == "development";
	}

	/**
	 * @to          One address, or several separated by commas. `cc` too.
	 * @replyTo     Where a reply goes, when not to the sender in MAIL_FROM.
	 * @fromName    The name shown as the sender, with MAIL_FROM's address.
	 * @attachments [ { name, mimeType, bytes } ]
	 *
	 * @return "sent", or "logged" in development without SMTP.
	 * @throws Mail.NotConfigured outside development without SMTP.
	 * @throws Mail.SendFailed    when the SMTP server refuses it.
	 */
	string function send(
		required string to,
		required string subject,
		required string body,
		string cc         = "",
		string replyTo    = "",
		string fromName   = "",
		array attachments = []
	){
		if ( !isConfigured() ) {
			if ( setting( "environment" ) == "development" ) {
				log.info( "Mail not sent (no SMTP_HOST). To: #arguments.to# | Subject: #arguments.subject# | Attachments: #arguments.attachments.len()##chr( 10 )##arguments.body#" );
				return "logged";
			}

			throw( type = "Mail.NotConfigured", message = "Email cannot be sent: SMTP is not configured on this server." );
		}

		try {
			cfmail(
				to       = arguments.to,
				cc       = arguments.cc,
				replyTo  = arguments.replyTo,
				from     = senderAs( arguments.fromName ),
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
				for ( var attachment in arguments.attachments ) {
					cfmailparam( file = attachment.name, type = attachment.mimeType, content = attachment.bytes, disposition = "attachment" );
				}

				writeOutput( arguments.body );
			}
		} catch ( any e ) {
			log.error( "Mail to [#arguments.to#] failed: #e.message#" );
			throw( type = "Mail.SendFailed", message = "The email could not be sent." );
		}

		return "sent";
	}

	/** MAIL_FROM, showing this name instead of its own. Quotes and line breaks are dropped, as they would end the header. */
	private string function senderAs( required string fromName ){
		var from = setting( "from" );
		var name = trim( reReplace( arguments.fromName, "[""<>\\\r\n]", "", "all" ) );

		if ( !len( name ) ) {
			return from;
		}

		var address = find( "<", from ) ? trim( listFirst( listLast( from, "<" ), ">" ) ) : from;

		return """#name#"" <#address#>";
	}

	private string function setting( required string name ){
		var mail = structKeyExists( variables.settings, "mail" ) ? variables.settings.mail : {};

		return structKeyExists( mail, arguments.name ) ? trim( mail[ arguments.name ] ) : "";
	}

}
