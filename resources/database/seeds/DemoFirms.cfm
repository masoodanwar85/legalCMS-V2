<cfsetting showdebugoutput="false" requesttimeout="120">
<cfcontent type="text/plain">
<cfscript>
/**
 * Create two demo firms for local development, each with the default roles
 * and an owner who can sign in.
 *
 *     Demo Law Firm    demo.localhost     owner@demo.localhost
 *     Second Law Firm  second.localhost   owner@second.localhost
 *
 * Both owners use the password `demo-password-123`. Local development only:
 * never run this against a database anyone else can reach.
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
 * Safe to run twice: whatever already exists is left alone. Refuses
 * any connection that is not from the machine itself.
 */

// A forwarded request came through a proxy, which may itself be on 127.0.0.1.
if ( !listFindNoCase( "127.0.0.1,::1,0:0:0:0:0:0:0:1", cgi.remote_addr ) || len( cgi.http_x_forwarded_for & cgi.http_x_real_ip & cgi.http_forwarded & cgi.http_via ) ) {
	writeOutput( "Refused: run this from the server itself, over 127.0.0.1." & chr( 10 ) );
	abort;
}

wb       = application.wirebox;
firms    = wb.getInstance( "FirmService@core" );
firmRepo = wb.getInstance( "FirmRepository@core" );
roles    = wb.getInstance( "RoleService@core" );
users    = wb.getInstance( "UserService@core" );

demo = [
	{ name : "Demo Law Firm", slug : "demo", domain : "demo.localhost" },
	{ name : "Second Law Firm", slug : "second", domain : "second.localhost" }
];

for ( entry in demo ) {
	firm = firmRepo.findBySlug( entry.slug );

	if ( isNull( firm ) ) {
		firm = firms.createFirm( name = entry.name, slug = entry.slug );
		firms.addDomain( firmId = firm.getId(), domain = entry.domain, isPrimary = true );
		writeOutput( "Created firm: #entry.name# at http://#entry.domain#:8600" & chr( 10 ) );
	} else {
		writeOutput( "Firm exists: #entry.name#" & chr( 10 ) );
	}

	roles.seedDefaultRolesForFirm( firm.getId() );

	email = "owner@" & entry.domain;
	owner = users.getUserByEmailForFirm( email, firm.getId() );

	if ( isNull( owner ) ) {
		owner = users.createUser( firm.getId(), "#entry.name# Owner", email, "demo-password-123" );
		users.assignRole( owner.getId(), roles.getRoleBySlugForFirm( "owner", firm.getId() ).getId() );
		writeOutput( "Created owner: #email#" & chr( 10 ) );
	} else {
		writeOutput( "Owner exists: #email#" & chr( 10 ) );
	}
}
</cfscript>
