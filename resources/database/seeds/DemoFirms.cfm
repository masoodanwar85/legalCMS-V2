<cfsetting showdebugoutput="false" requesttimeout="120">
<cfcontent type="text/plain">
<cfscript>
/**
 * Create two demo firms for local development.
 *
 *     Demo Law Firm    demo.localhost
 *     Second Law Firm  second.localhost
 *
 * Browsers resolve every `*.localhost` name to 127.0.0.1, so each firm is
 * reachable at http://<slug>.localhost:8600 with no hosts-file edits. Two
 * firms rather than one so that isolation can be seen by hand, not only in
 * the specs.
 *
 * ## Running it
 *
 * Kept out of the webroot on purpose. Copy it in, run it, delete it:
 *
 *     cp resources/database/seeds/DemoFirms.cfm public/__demofirms.cfm
 *     curl http://127.0.0.1:8600/__demofirms.cfm
 *     rm public/__demofirms.cfm
 *
 * Safe to run twice: a firm whose slug already exists is left alone. Refuses
 * any connection that is not from the machine itself.
 */

if ( !listFindNoCase( "127.0.0.1,::1,0:0:0:0:0:0:0:1", cgi.remote_addr ) ) {
	writeOutput( "Refused: run this from the server itself, over 127.0.0.1." & chr( 10 ) );
	abort;
}

firms   = application.wirebox.getInstance( "FirmService@core" );
firmRepo = application.wirebox.getInstance( "FirmRepository@core" );

demo = [
	{ name : "Demo Law Firm", slug : "demo", domain : "demo.localhost" },
	{ name : "Second Law Firm", slug : "second", domain : "second.localhost" }
];

for ( entry in demo ) {
	if ( firmRepo.existsBySlug( entry.slug ) ) {
		writeOutput( "Exists:  #entry.name# (#entry.slug#)" & chr( 10 ) );
		continue;
	}

	firm = firms.createFirm( name = entry.name, slug = entry.slug );
	firms.addDomain( firmId = firm.getId(), domain = entry.domain, isPrimary = true );

	writeOutput( "Created: #entry.name# at http://#entry.domain#:8600" & chr( 10 ) );
}
</cfscript>
