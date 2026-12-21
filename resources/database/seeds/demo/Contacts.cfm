<cfscript>
// Contacts, clients, identity checks and the enquiries behind every matter. Included by DemoData.cfm.

// key, title, given, middle, family, occupation, birth year (0 = none), street, suburb, postcode, mobile
for ( row in [
	[ "nguyen", "Ms", "Linh", "", "Nguyen-Vale", "Nurse", 1988, "14 Example Street", "Marrickville", "2204", "0491 570 006" ],
	[ "harpert", "Mr", "Thomas", "James", "Harperfield", "Electrician", 1979, "3/22 Sample Road", "Penrith", "2750", "0491 570 156" ],
	[ "harperj", "Ms", "Joanna", "", "Harperfield", "Teacher", 1981, "8 Placeholder Lane", "Penrith", "2750", "0491 570 157" ],
	[ "kaur", "Ms", "Simran", "", "Kaurwood", "Warehouse supervisor", 1992, "51 Example Avenue", "Blacktown", "2148", "0491 570 158" ],
	[ "walter", "Mr", "Walter", "George", "Bennettsmith", "Retired", 1941, "7 Sample Crescent", "Katoomba", "2780", "" ],
	[ "margaret", "Mrs", "Margaret", "", "Bennettsmith", "Retired", 1944, "7 Sample Crescent", "Katoomba", "2780", "0491 570 159" ],
	[ "peter", "Mr", "Peter", "", "Bennettsmith", "Surveyor", 1970, "19 Example Parade", "Orange", "2800", "0491 570 110" ],
	[ "rossi", "Mr", "Marco", "", "Rossifield", "Cafe owner", 1975, "102 Sample Street", "Leichhardt", "2040", "0491 570 313" ],
	[ "fiona", "Ms", "Fiona", "Clare", "O'Sullivale", "Pharmacist", 1968, "33 Placeholder Street", "Hornsby", "2077", "0491 570 737" ],
	[ "ibrahim", "Dr", "Yusuf", "", "Ibrahimson", "Dentist", 1963, "5 Example Place", "Epping", "2121", "0491 571 266" ],
	[ "chandra", "Mr", "Arjun", "", "Chandravale", "Software developer", 1990, "9/40 Sample Parade", "Parramatta", "2150", "0491 571 491" ],
	[ "wells", "Ms", "Catherine", "", "Wellsworth", "Barrister", 0, "Level 9, 1 Example Chambers", "Sydney", "2000", "0491 571 804" ],
	[ "doyle", "Mr", "Patrick", "", "Doylebridge", "Building consultant", 0, "6 Placeholder Road", "Newcastle", "2300", "0491 572 549" ],
	[ "rosa", "Mrs", "Rosa", "", "Iannellio", "Retired", 1938, "102 Sample Street", "Leichhardt", "2040", "" ]
] ) {
	person = { "title" : row[ 2 ], "givenNames" : row[ 3 ], "middleNames" : row[ 4 ], "familyName" : row[ 5 ], "occupation" : row[ 6 ] };
	if ( row[ 7 ] ) {
		person[ "dateOfBirth" ] = row[ 7 ] & "-04-12";
	}
	if ( row[ 1 ] == "walter" ) {
		person[ "dateOfDeath" ] = d( -150 );
	}
	if ( row[ 1 ] == "rosa" ) {
		person[ "dateOfDeath" ] = d( -75 );
	}
	make( "contact." & row[ 1 ], "hannah", "contacts", {
		"kind" : "individual", "individual" : person,
		"addresses" : [ { "kind" : row[ 7 ] ? "residential" : "business", "line1" : row[ 8 ], "suburb" : row[ 9 ], "state" : "NSW", "postcode" : row[ 10 ] } ],
		"emails" : [ { "kind" : row[ 7 ] ? "personal" : "work", "email" : "#row[ 1 ]#@contacts.invalid" } ],
		"phones" : len( row[ 11 ] ) ? [ { "kind" : "mobile", "number" : row[ 11 ] } ] : [],
		"aliases" : row[ 1 ] == "margaret" ? [ "Peg Bennettsmith" ] : [],
		"notes" : "Made-up person for the demo."
	} );
}

// key, legal name, trading name, type, street, suburb, postcode, phone
for ( row in [
	[ "bluegum", "Bluegum Thistle Bakery Pty Ltd", "Bluegum Bakery", "company", "102 Sample Street", "Leichhardt", "2040", "02 5550 0031" ],
	[ "harbourline", "Harbourline Example Constructions Pty Ltd", "Harbourline", "company", "Unit 4, 60 Example Drive", "Botany", "2019", "02 5550 0032" ],
	[ "coastline", "Coastline Sample Freight Pty Ltd", "Coastline Freight", "company", "18 Placeholder Way", "Wollongong", "2500", "02 5550 0033" ],
	[ "kestrel", "Kestrel Example Fitouts Pty Ltd", "", "company", "2 Sample Court", "Alexandria", "2015", "02 5550 0034" ],
	[ "lender", "Meridian Sample Lending Ltd", "", "company", "Level 3, 200 Example Street", "Sydney", "2000", "02 5550 0035" ],
	[ "quill", "Quillfeather Example Lawyers", "", "partnership", "Level 5, 90 Sample Street", "Sydney", "2000", "02 5550 0036" ],
	[ "tallow", "Tallowood Sample Property Trust", "", "trust", "77 Example Road", "Chatswood", "2067", "02 5550 0037" ],
	[ "parcel", "Parcelwise Example Logistics Pty Ltd", "", "company", "11 Placeholder Avenue", "Blacktown", "2148", "02 5550 0038" ]
] ) {
	make( "contact." & row[ 1 ], "hannah", "contacts", {
		"kind" : "organisation", "organisation" : { "legalName" : row[ 2 ], "tradingName" : row[ 3 ], "organisationType" : row[ 4 ] },
		"addresses" : [ { "kind" : "business", "line1" : row[ 5 ], "suburb" : row[ 6 ], "state" : "NSW", "postcode" : row[ 7 ] } ],
		"emails" : [ { "kind" : "work", "email" : "office@#row[ 1 ]#.invalid" } ],
		"phones" : [ { "kind" : "work", "number" : row[ 8 ] } ],
		"notes" : "Made-up business for the demo."
	} );
}

for ( row in [
	[ "harpers", "harpert", "harperj", "spouse", "Separated" ], [ "bennetts", "margaret", "peter", "parent", "" ], [ "walter", "walter", "margaret", "spouse", "" ],
	[ "rossi", "rossi", "bluegum", "director", "Runs the bakery" ], [ "rosa", "rosa", "rossi", "parent", "" ]
] ) {
	make( "relation." & row[ 1 ], "hannah", "contact-relationships", { "contactId" : idOf( "contact." & row[ 2 ] ), "relatedContactId" : idOf( "contact." & row[ 3 ] ), "relationship" : row[ 4 ], "description" : row[ 5 ] } );
}

for ( row in [
	[ "nguyen", 310 ], [ "harpert", 280 ], [ "kaur", 120 ], [ "margaret", 145 ], [ "rossi", 330 ], [ "fiona", 95 ], [ "ibrahim", 420 ],
	[ "chandra", 200 ], [ "bluegum", 300 ], [ "harbourline", 260 ], [ "coastline", 180 ]
] ) {
	make( "client." & row[ 1 ], "daniel", "clients", { "contactId" : idOf( "contact." & row[ 1 ] ), "openedOn" : wd( -row[ 2 ] ), "notes" : "Sample client" } );
}

make( "authority.rossi", "daniel", "contact-authorities", {
	"organisationContactId" : idOf( "contact.bluegum" ), "personContactId" : idOf( "contact.rossi" ), "authorityType" : "director",
	"evidence" : "Sample company search on file", "validFrom" : d( -300 )
} );

for ( row in [
	[ "nguyen", 305, "in_person", "verified", [ [ "passport", "Sample passport office", "1234", 900 ], [ "drivers_licence", "Sample licence office", "5678", 400 ] ] ],
	[ "chandra", 198, "video", "verified", [ [ "drivers_licence", "Sample licence office", "2468", 700 ] ] ],
	[ "margaret", 140, "in_person", "verified", [ [ "drivers_licence", "Sample licence office", "1357", 60 ] ] ],
	[ "bluegum", 295, "other", "verified", [ [ "company_search", "Sample company register", "", 0 ] ] ],
	[ "kaur", 118, "digital_id", "referred", [] ]
] ) {
	papers = [];
	for ( paper in row[ 5 ] ) {
		entry = { "documentType" : paper[ 1 ], "issuer" : paper[ 2 ], "numberLast4" : paper[ 3 ] };
		if ( paper[ 4 ] ) {
			entry[ "expiresOn" ] = d( paper[ 4 ] );
		}
		papers.append( entry );
	}
	make( "identity." & row[ 1 ], "daniel", "contact-verifications", {
		"contactId" : idOf( "contact." & row[ 1 ] ), "verifiedOn" : wd( -row[ 2 ] ), "verificationMethod" : row[ 3 ], "outcome" : row[ 4 ], "standard" : "Sample checklist",
		"reviewOn" : wd( 365 - row[ 2 ] ), "notes" : row[ 4 ] == "referred" ? "Name on the card did not match. Asked for another document." : "Sample check",
		"staffId" : idOf( "staff.daniel" ), "documents" : papers
	} );
}

/* ---------- enquiries ---------- */

/** A new enquiry. `others` are the other side: a contact key, or a typed name. */
function enquire( required string key, required numeric daysAgo, required string source, required string summary, required string type, required string staff, required array clients, array others = [], struct extra = {} ){
	if ( has( "enquiry." & arguments.key ) ) {
		return idOf( "enquiry." & arguments.key );
	}
	var parties = [];
	for ( var clientKey in arguments.clients ) {
		parties.append( partyOf( clientKey, "prospective_client" ) );
	}
	for ( var other in arguments.others ) {
		parties.append( partyOf( other, "other_party" ) );
	}
	var body = {
		"receivedAt" : wd( -arguments.daysAgo ) & " 10:30", "source" : arguments.source, "summary" : arguments.summary,
		"practiceAreaId" : idOf( "area." & AREA_OF[ arguments.type ] ), "matterTypeId" : idOf( "type." & arguments.type ),
		"assignedStaffId" : idOf( "staff." & arguments.staff ), "parties" : parties
	};
	structAppend( body, arguments.extra );
	return make( "enquiry." & arguments.key, "hannah", "enquiries", body );
}

/** A contact by key, or { given, family } for someone not on file yet. */
struct function partyOf( required any person, required string role ){
	if ( isStruct( arguments.person ) ) {
		return { "role" : arguments.role, "kind" : "individual", "givenNames" : arguments.person.given, "familyName" : arguments.person.family, "email" : "#lCase( arguments.person.given )#@contacts.invalid", "phone" : arguments.person.phone };
	}
	var contact = api( "hannah", "GET", "contacts/" & idOf( "contact." & arguments.person ) );
	return contact.kind == "individual"
		? { "role" : arguments.role, "kind" : "individual", "contactId" : contact.id, "givenNames" : contact.individual.givenNames, "familyName" : contact.individual.familyName }
		: { "role" : arguments.role, "kind" : "organisation", "contactId" : contact.id, "organisationName" : contact.organisation.legalName };
}

/** Run the conflict check and decide it. */
function clear( required string key, string outcome = "no_conflict", string reasons = "The names found are this client's own records. Nobody we act against." ){
	if ( !has( "check." & arguments.key ) ) {
		var enquiry = api( "daniel", "POST", "enquiries/#idOf( 'enquiry.' & arguments.key )#/check", { "version" : versionOf( "enquiries", idOf( "enquiry." & arguments.key ) ) }, "check." & arguments.key );
		note( "check." & arguments.key, queryExecute(
			"SELECT id FROM conflict_checks WHERE firm_id = :firmId AND enquiry_id = :enquiryId ORDER BY id DESC LIMIT 1",
			{ firmId : { value : seed.firmId, cfsqltype : "cf_sql_bigint" }, enquiryId : { value : idOf( "enquiry." & arguments.key ), cfsqltype : "cf_sql_bigint" } }
		).id );
	}
	act( "decide." & arguments.key, "daniel", "conflict-checks", idOf( "check." & arguments.key ), "decide", { "outcome" : arguments.outcome, "reasons" : arguments.reasons } );
}

AREA_OF = { "purchase" : "property", "financial" : "family", "dispute" : "lit", "will" : "estates", "probate" : "estates", "agreement" : "commercial", "dismissal" : "employment" };

// One accepted enquiry behind each matter: key, days ago, source, summary, type, staff, clients, other side.
for ( row in [
	[ "nguyen", 88, "referral", "Buying a house in Marrickville. Contract received from the agent.", "purchase", "mei", [ "nguyen" ], [ "tallow" ] ],
	[ "harper", 205, "phone", "Separated last year. Wants to settle the house and savings.", "financial", "daniel", [ "harpert" ], [ "harperj" ] ],
	[ "parenting", 200, "phone", "Also wants written arrangements for the two children.", "financial", "daniel", [ "harpert" ], [ "harperj" ] ],
	[ "rossi", 160, "referral", "Cafe fitout has leaks and the builder will not come back.", "dispute", "daniel", [ "rossi" ], [ "kestrel" ] ],
	[ "kaur", 110, "web", "Dismissed after raising a safety problem.", "dismissal", "owner", [ "kaur" ], [ "parcel" ] ],
	[ "lease", 95, "email", "The bakery lease ends soon and the landlord sent a new one.", "agreement", "mei", [ "bluegum" ], [ "tallow" ] ],
	[ "supply", 70, "email", "Wants terms for selling bread to cafes.", "agreement", "mei", [ "bluegum" ], [] ],
	[ "debt", 130, "phone", "A customer has not paid for finished building work.", "dispute", "owner", [ "harbourline" ], [ { given : "Isla", family : "Fraserdale", phone : "0491 572 665" } ] ],
	[ "sale", 150, "referral", "Selling the Wollongong depot business.", "agreement", "principal", [ "coastline" ], [ "parcel" ] ],
	[ "bennett", 140, "walk_in", "Husband died. She is the executor of his will.", "probate", "owner", [ "margaret" ], [] ],
	[ "iannelli", 68, "referral", "Mother died without a will that anyone can find.", "probate", "daniel", [ "rossi" ], [] ],
	[ "fiona", 40, "web", "Wants a new will and powers of attorney.", "will", "sofia", [ "fiona" ], [] ],
	[ "ibrahim", 400, "phone", "Updating a will after selling the practice.", "will", "daniel", [ "ibrahim" ], [] ],
	[ "chandra", 190, "web", "Buying a unit in Parramatta.", "purchase", "mei", [ "chandra" ], [ { given : "Gwen", family : "Abbotsford-Lane", phone : "0491 572 983" } ] ],
	[ "loan", 92, "email", "Lending money to her son and wants it written down.", "agreement", "mei", [ "fiona" ], [] ]
] ) {
	enquire( row[ 1 ], row[ 2 ], row[ 3 ], row[ 4 ], row[ 5 ], row[ 6 ], row[ 7 ], row[ 8 ] );
	if ( row[ 1 ] == "sale" ) {
		clear( row[ 1 ], "act_with_consent", "Sample decision: we once spoke to the buyer about another job. Both agreed in writing." );
		if ( !has( "consent.sale" ) ) {
			api( "daniel", "POST", "conflict-checks/#idOf( 'check.sale' )#/consent", { "givenBy" : "Coastline Sample Freight Pty Ltd", "givenOn" : wd( -148 ), "consentMethod" : "written", "reference" : "Sample letter 1", "notes" : "Signed by a director." }, "consent.sale" );
			note( "consent.sale", 0 );
		}
	} else {
		clear( row[ 1 ] );
	}
	act( "accept." & row[ 1 ], "daniel", "enquiries", idOf( "enquiry." & row[ 1 ] ), "accept" );
}

// And some at every other stage.
enquire( "new1", 1, "phone", "Neighbour's tree fell on the fence. Wants to know who pays.", "dispute", "daniel", [ { given : "Dale", family : "Northcottage", phone : "0491 573 770" } ], [ { given : "Beryl", family : "Hillsdaleton", phone : "0491 573 087" } ] );
enquire( "new2", 2, "web", "Offer accepted on a unit. Needs a contract review this week.", "purchase", "mei", [ { given : "Tess", family : "Quarryman", phone : "0491 574 118" } ], [], { "urgentDate" : wd( 3 ), "urgentNote" : "Cooling off ends (date given by the caller, not checked)" } );
enquire( "waiting", 4, "email", "Wants to claim against Harbourline over a cracked slab.", "dispute", "principal", [ { given : "Noel", family : "Pemberfield", phone : "0491 574 632" } ], [ "harbourline" ] );
if ( !has( "check.waiting" ) ) {
	api( "daniel", "POST", "enquiries/#idOf( 'enquiry.waiting' )#/check", { "version" : versionOf( "enquiries", idOf( "enquiry.waiting" ) ) }, "check.waiting" );
	note( "check.waiting", 0 );
}
enquire( "accepted", 6, "referral", "Employment contract for a new manager.", "agreement", "mei", [ "coastline" ] );
clear( "accepted" );
act( "accept.accepted", "daniel", "enquiries", idOf( "enquiry.accepted" ), "accept" );
enquire( "declined", 18, "phone", "Wants to sue Coastline Freight over a late delivery.", "dispute", "daniel", [ { given : "Gina", family : "Tarrantvale", phone : "0491 575 254" } ], [ "coastline" ] );
clear( "declined", "cannot_act", "Coastline Freight is our client." );
act( "decline.declined", "daniel", "enquiries", idOf( "enquiry.declined" ), "decline", { "outcomeReason" : "We act for the other side. Suggested finding another firm." } );
enquire( "withdrawn", 25, "walk_in", "Asked about a will, then decided to wait.", "will", "sofia", [ { given : "Ruth", family : "Ellersliedale", phone : "0491 575 789" } ] );
act( "withdraw.withdrawn", "hannah", "enquiries", idOf( "enquiry.withdrawn" ), "withdraw", { "outcomeReason" : "Will call again next year." } );

for ( row in [ [ "nguyen", 87, "mei", 30, "Went through the contract and the building report." ], [ "rossi", 158, "daniel", 45, "Saw photos of the leaks. Asked for the invoices." ], [ "bennett", 139, "owner", 60, "Brought the original will and the death certificate." ], [ "accepted", 5, "mei", 20, "Sent the current contract by email." ] ] ) {
	make( "consult." & row[ 1 ], "daniel", "consultations", { "enquiryId" : idOf( "enquiry." & row[ 1 ] ), "heldAt" : wd( -row[ 2 ] ) & " 14:00", "durationMinutes" : row[ 4 ], "staffId" : idOf( "staff." & row[ 3 ] ), "notes" : row[ 5 ] } );
}
</cfscript>
