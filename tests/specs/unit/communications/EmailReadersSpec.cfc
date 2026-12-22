/**
 * Reading email files: charsets, transfer encodings, odd addresses and dates,
 * and files that are large, damaged or made to do harm. The two fixtures in
 * tests/resources/email are read end to end by CommunicationsApiSpec.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	function beforeAll(){
		super.beforeAll();
		variables.words = getInstance( "EmailText@communications" );
		variables.eml   = getInstance( "EmlReader@communications" );
		variables.msg   = getInstance( "MsgReader@communications" );
		variables.LF    = chr( 10 );
	}

	function run(){
		describe( "EmailText", function(){

			it( "reads dates with their zone as UTC, and gives nothing for one that is not real", function(){
				expect( words.parseDate( "Wed, 4 Nov 2026 09:15:30 +1100 (AEDT)" ) ).toBe( "2026-11-03 22:15:30" );
				expect( words.parseDate( "1 Jun 2026 10:00 -0330" ) ).toBe( "2026-06-01 13:30:00" );
				expect( words.parseDate( "Thu, 01 Jan 2026 00:00:00 GMT" ) ).toBe( "2026-01-01 00:00:00" );
				expect( words.parseDate( "31 Feb 2026 10:00:00 +0000" ) ).toBe( "" );
				expect( words.parseDate( "yesterday" ) ).toBe( "" );
			} );

			it( "reads names that hold commas, quotes and encoded words", function(){
				var found = words.parseAddresses( """Solicitor, Ann"" <Ann@Example.test>, bob@example.test (Bob), Family: =?utf-8?Q?Zo=C3=AB?= <z@example.test>;" );

				expect( found.len() ).toBe( 3 );
				expect( found[ 1 ].name ).toBe( "Solicitor, Ann" );
				expect( found[ 1 ].address ).toBeWithCase( "ann@example.test" );
				expect( found[ 2 ].name ).toBe( "Bob" );
				expect( found[ 3 ].name ).toBe( "Zo#chr( 235 )#" );
				expect( words.parseAddresses( "undisclosed-recipients:;" ) ).toBeEmpty();
			} );

			it( "turns HTML into text with nothing left that could run", function(){
				var text = words.htmlToText( "<head><title>x</title></head><p>One &amp; two</p><script>alert(1)</script><!-- hidden --><p onclick='x()'>&lt;b&gt; &##8217;</p>" );

				expect( text ).toBe( "One & two#LF#<b> #chr( 8217 )#" );
			} );

			it( "takes time in step with the length of a message, not its square", function(){
				var long  = repeatString( "<div><style>a</style><p>word &##65;</p><!-- c --></div>", 40000 );
				var start = getTickCount();
				var text  = words.htmlToText( long );

				expect( text ).toInclude( "word A" );
				// Unclosed ones, which would each search to the end.
				words.htmlToText( repeatString( "<style><!--", 40000 ) );
				words.htmlToText( repeatString( "<a", 200000 ) & "<br>" );
				words.htmlToText( "<head>" & repeatString( "</head", 100000 ) );
				words.tidy( repeatString( " ", 300000 ) & "x" );
				expect( getTickCount() - start ).toBeLT( 15000 );
			} );

		} );

		describe( "EmlReader", function(){

			it( "reads base64 with a large attachment exactly", function(){
				var bytes   = charsetDecode( repeatString( "0123456789abcdef", 300000 ), "utf-8" );
				var encoded = createObject( "java", "java.util.Base64" ).getMimeEncoder().encodeToString( bytes );
				var found   = eml.read( charsetDecode(
					"From: a@example.test#LF#To: b@example.test#LF#Content-Type: application/pdf; name=big.pdf#LF#Content-Transfer-Encoding: base64#LF##LF#" & encoded,
					"iso-8859-1"
				) );

				expect( found.attachments.len() ).toBe( 1 );
				expect( hash( found.attachments[ 1 ].bytes, "SHA-256" ) ).toBe( hash( bytes, "SHA-256" ) );
			} );

			it( "takes the HTML when the plain text beside it was left empty, and keeps text on either side of it", function(){
				var made = ( required string kind, required string plain, required string html, string more = "" ) => eml.read( charsetDecode(
					"From: a@example.test#LF#To: b@example.test#LF#Content-Type: multipart/#kind#; boundary=x#LF##LF#--x#LF#Content-Type: text/plain#LF##LF##plain##LF#--x#LF#Content-Type: text/html#LF##LF##html##LF##more#--x--",
					"iso-8859-1"
				) ).body;

				expect( made( "alternative", " ", "<p>Yes, sell</p>" ) ).toBe( "Yes, sell" );
				expect( made( "alternative", "Yes, sell", "<p>Yes, <b>sell</b></p>" ) ).toBe( "Yes, sell" );
				expect( made( "mixed", "Before", "<p>After</p>", "--x#LF#Content-Type: text/plain#LF##LF#Footer#LF#" ) ).toBe( "Before#LF##LF#After#LF##LF#Footer" );
			} );

			it( "copies out a file sent as plain text exactly, or says it cannot", function(){
				var CRLF = chr( 13 ) & LF;
				var made = ( required string body ) => eml.read( charsetDecode(
					"From: a@example.test#CRLF#To: b@example.test#CRLF#Content-Type: text/csv; name=a.csv#CRLF##CRLF#" & body,
					"iso-8859-1"
				) ).attachments[ 1 ];

				expect( charsetEncode( made( "a,b#CRLF#1,2#CRLF#" ).bytes, "utf-8" ) ).toBe( "a,b#CRLF#1,2#CRLF#" );
				expect( made( "a,b#CRLF#1,2#CRLF#" ).isUnclear ).toBeFalse();
				expect( made( "a,b#LF#1,2#CRLF#" ).isUnclear ).toBeTrue();
			} );

			it( "stops at parts nested without end", function(){
				var nested = "From: a@example.test#LF#To: b@example.test#LF#";

				for ( var i = 1; i <= 40; i++ ) {
					nested &= "Content-Type: multipart/mixed; boundary=b#i##LF##LF#--b#i##LF#";
				}

				expect( function(){
					eml.read( charsetDecode( nested & LF & "Hi", "iso-8859-1" ) );
				} ).toThrow( type = "Communications.InvalidEmail" );
			} );

		} );

		describe( "MsgReader", function(){

			it( "refuses a damaged file, and never hangs or fails any other way", function(){
				var good = binaryEncode( fileReadBinary( expandPath( "/tests/resources/email/outlook.msg" ) ), "hex" );

				// The same places every run: header, allocation table and directory.
				for ( var at = 24; at < len( good ) - 4; at += 602 ) {
					var bad = left( good, at ) & "FF07" & mid( good, at + 5, len( good ) );

					try {
						msg.read( binaryDecode( bad, "hex" ) );
					} catch ( "Communications.InvalidEmail" e ) {
						expect( e.extendedInfo ).toBe( "file" );
					}
				}
			} );

		} );
	}

}
