<cfscript>
// Offices, roles, sign-ins, staff and billing rates. Included by DemoData.cfm.

make( "office.sydney", "owner", "offices", { "name" : "Sydney" } );
make( "office.parra", "owner", "offices", { "name" : "Parramatta" } );

// The first office's address prints on invoices. An address somebody has already entered is left alone.
for ( row in [ [ "sydney", "Level 2, 100 Example Street", "Sydney", "2000" ], [ "parra", "Suite 5, 20 Sample Street", "Parramatta", "2150" ] ] ) {
	key = "office." & row[ 1 ];
	if ( !has( key & ".address" ) ) {
		if ( len( trim( api( "owner", "GET", "offices/#idOf( key )#" ).street ) ) ) {
			note( key & ".address", idOf( key ) );
		} else {
			act( key & ".address", "owner", "offices", idOf( key ), "", { "street" : row[ 2 ], "suburb" : row[ 3 ], "state" : "NSW", "postcode" : row[ 4 ] } );
		}
	}
}
for ( row in [ [ "lit", "Litigation" ], [ "prop", "Property and Commercial" ], [ "priv", "Family, Wills and Estates" ], [ "admin", "Administration" ] ] ) {
	make( "dept." & row[ 1 ], "owner", "departments", { "name" : row[ 2 ] } );
}
for ( row in [ [ "principal", "Principal" ], [ "senior", "Senior Solicitor" ], [ "solicitor", "Solicitor" ], [ "paralegal", "Paralegal" ], [ "accounts", "Accounts Manager" ], [ "reception", "Receptionist" ] ] ) {
	make( "job." & row[ 1 ], "owner", "job-titles", { "name" : row[ 2 ] } );
}

view = [ "firm.view", "staff.view", "setup.view", "contacts.view", "clients.view", "matters.view", "tasks.view", "tasks.manage", "calendar.view" ];

if ( !has( "role.principal" ) ) {
	make( "role.principal", "owner", "roles", {
		"name"        : "Principal",
		"description" : "Runs the practice and gives second approvals.",
		"permissions" : api( "owner", "GET", "permissions" ).map( ( p ) => p.slug )
	} );
}
make( "role.solicitor", "owner", "roles", {
	"name"        : "Solicitor",
	"description" : "Runs matters. Sees trust money but cannot move it.",
	"permissions" : duplicate( view ).append( [
		"contacts.manage", "clients.manage", "intake.view", "intake.manage", "conflicts.decide", "identity.view", "identity.manage",
		"matters.manage", "matters.close", "tasks.approve", "calendar.manage", "deadlines.verify", "proceedings.view", "proceedings.manage",
		"documents.view", "documents.manage", "documents.approve", "templates.manage", "billing.view", "billing.manage", "trust.view",
		"estates.view", "estates.manage", "communications.view", "communications.manage"
	], true )
} );
make( "role.paralegal", "owner", "roles", {
	"name"        : "Paralegal",
	"description" : "Helps on matters and records time. Cannot approve work or issue a bill.",
	"permissions" : duplicate( view ).append( [
		"contacts.manage", "intake.view", "matters.manage", "calendar.manage", "proceedings.view", "proceedings.manage",
		"documents.view", "documents.manage", "billing.view", "billing.manage", "estates.view", "estates.manage",
		"communications.view", "communications.manage"
	], true )
} );
make( "role.accounts", "owner", "roles", {
	"name"        : "Accounts",
	"description" : "Bills, payments and the trust account.",
	"permissions" : duplicate( view ).append( [
		"billing.view", "billing.manage", "billing.issue", "billing.payments", "billing.rates", "trust.view", "trust.manage", "trust.receipt",
		"trust.withdraw", "trust.reconcile", "documents.view"
	], true )
} );
make( "role.reception", "owner", "roles", {
	"name"        : "Reception",
	"description" : "Takes enquiries and keeps the diary.",
	"permissions" : duplicate( view ).append( [ "contacts.manage", "intake.view", "intake.manage", "identity.view", "calendar.manage" ], true )
} );

// key, first, last, initials, email name, role, job, office, department, fee earner, started (days ago), phone, hourly rate
people = [
	[ "principal", "Priya", "Raman", "PR", "principal", "principal", "principal", "sydney", "lit", true, 2900, "02 5550 0011", "520.00" ],
	[ "daniel", "Daniel", "Okafor", "DO", "solicitor", "solicitor", "senior", "sydney", "lit", true, 1700, "02 5550 0012", "430.00" ],
	[ "mei", "Mei", "Tanaka", "MT", "mei.tanaka", "solicitor", "solicitor", "parra", "prop", true, 800, "02 5550 0013", "350.00" ],
	[ "sofia", "Sofia", "Marino", "SM", "paralegal", "paralegal", "paralegal", "sydney", "priv", true, 420, "02 5550 0014", "190.00" ],
	[ "graham", "Graham", "Whitlow", "GW", "accounts", "accounts", "accounts", "sydney", "admin", false, 2100, "02 5550 0015", "" ],
	[ "hannah", "Hannah", "Leeds", "HL", "reception", "reception", "reception", "sydney", "admin", false, 260, "02 5550 0016", "" ]
];
for ( p in people ) {
	make( "user." & p[ 1 ], "owner", "users", { "name" : "#p[ 2 ]# #p[ 3 ]#", "email" : "#p[ 5 ]#@demo.localhost", "password" : PASSWORD, "roleIds" : [ idOf( "role." & p[ 6 ] ) ] } );
	make( "staff." & p[ 1 ], "owner", "staff", {
		"firstName" : p[ 2 ], "lastName" : p[ 3 ], "initials" : p[ 4 ], "email" : "#p[ 5 ]#@demo.invalid", "phone" : p[ 12 ], "isFeeEarner" : p[ 10 ],
		"startedOn" : d( -p[ 11 ] ), "jobTitleId" : idOf( "job." & p[ 7 ] ), "userId" : idOf( "user." & p[ 1 ] ),
		"officeIds" : [ idOf( "office." & p[ 8 ] ) ], "primaryOfficeId" : idOf( "office." & p[ 8 ] ), "departmentIds" : [ idOf( "dept." & p[ 9 ] ) ]
	} );
}

// The owner's own staff record, so My work, timers and time entries work when signed in as the owner.
if ( !has( "staff.owner" ) && !queryExecute(
	"SELECT id FROM staff WHERE firm_id = :firmId AND user_id = :userId",
	{ firmId : { value : seed.firmId, cfsqltype : "cf_sql_bigint" }, userId : { value : seed.users.owner, cfsqltype : "cf_sql_bigint" } }
).recordCount ) {
	make( "staff.owner", "owner", "staff", {
		"firstName" : "Robin", "lastName" : "Ashgrove", "initials" : "RA", "email" : "owner@demo.invalid", "phone" : "02 5550 0010", "isFeeEarner" : true,
		"startedOn" : d( -3600 ), "jobTitleId" : idOf( "job.principal" ), "userId" : seed.users.owner,
		"officeIds" : [ idOf( "office.sydney" ), idOf( "office.parra" ) ], "primaryOfficeId" : idOf( "office.sydney" ), "departmentIds" : [ idOf( "dept.lit" ) ]
	} );
}
if ( !has( "staff.owner" ) ) {
	note( "staff.owner", queryExecute(
		"SELECT id FROM staff WHERE firm_id = :firmId AND user_id = :userId",
		{ firmId : { value : seed.firmId, cfsqltype : "cf_sql_bigint" }, userId : { value : seed.users.owner, cfsqltype : "cf_sql_bigint" } }
	).id );
}

// Nobody here has a real mailbox, so no reminder emails.
muteReminders( "owner", seed.users.owner );
for ( p in people ) {
	muteReminders( p[ 1 ], idOf( "user." & p[ 1 ] ) );
}

for ( row in [ [ "owner", "Principal of a law practice" ], [ "principal", "Principal of a law practice" ], [ "daniel", "Employee of a law practice" ], [ "mei", "Employee of a law practice" ] ] ) {
	make( "cert." & row[ 1 ], "owner", "practising-certificates", {
		"staffId" : idOf( "staff." & row[ 1 ] ), "jurisdiction" : "New South Wales", "category" : row[ 2 ], "certificateNumber" : "SAMPLE-" & uCase( row[ 1 ] ),
		"conditions" : row[ 1 ] == "mei" ? "Sample condition: supervised practice" : "", "validFrom" : d( -170 ), "validTo" : d( row[ 1 ] == "daniel" ? 24 : 195 )
	} );
}

make( "rate.owner", "graham", "billing-rates", { "staffId" : idOf( "staff.owner" ), "effectiveFrom" : d( -400 ), "hourlyRate" : "560.00", "note" : "Sample rate" } );
for ( p in people ) {
	if ( len( p[ 13 ] ) ) {
		make( "rate." & p[ 1 ], "graham", "billing-rates", { "staffId" : idOf( "staff." & p[ 1 ] ), "effectiveFrom" : d( -400 ), "hourlyRate" : p[ 13 ], "note" : "Sample rate" } );
	}
}
make( "rate.mei2", "graham", "billing-rates", { "staffId" : idOf( "staff.mei" ), "effectiveFrom" : d( 30 ), "hourlyRate" : "370.00", "note" : "Sample rate from the annual review" } );
</cfscript>
