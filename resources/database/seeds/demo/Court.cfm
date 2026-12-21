<cfscript>
// Proceedings, deadlines and the diary. Included by DemoData.cfm.

COURT = "Sample Local Court (demo)";

make( "case.rossi", "daniel", "proceedings", { "matterId" : idOf( "matter.rossi" ), "title" : "Rossifield v Kestrel Example Fitouts Pty Ltd", "courtName" : "Sample District Court (demo)", "registry" : "Sydney", "division" : "Civil", "fileNumber" : "SAMPLE/0001", "jurisdictionId" : NSW, "commencedOn" : wd( -100 ), "notes" : "Made-up case." } );
make( "case.debt", "owner", "proceedings", { "matterId" : idOf( "matter.debt" ), "title" : "Harbourline Example Constructions v Fraserdale", "courtName" : COURT, "registry" : "Downing Centre", "fileNumber" : "SAMPLE/0002", "jurisdictionId" : NSW, "commencedOn" : wd( -55 ) } );
make( "case.kaur", "owner", "proceedings", { "matterId" : idOf( "matter.kaur" ), "title" : "Kaurwood v Parcelwise Example Logistics", "courtName" : "Sample Workplace Tribunal (demo)", "fileNumber" : "SAMPLE/0003", "commencedOn" : wd( -90 ) } );

for ( row in [
	[ "rossi", "rossi", "plaintiff", "wells", true ], [ "rossi", "kestrel", "defendant", "quill", false ], [ "debt", "harbourline", "plaintiff", "", true ],
	[ "kaur", "kaur", "applicant", "", true ], [ "kaur", "parcel", "respondent", "", false ]
] ) {
	body = { "proceedingId" : idOf( "case." & row[ 1 ] ), "contactId" : idOf( "contact." & row[ 2 ] ), "role" : row[ 3 ], "isOurClient" : row[ 5 ] };
	if ( len( row[ 4 ] ) ) {
		body[ "representedById" ] = idOf( "contact." & row[ 4 ] );
	}
	make( "caseparty.#row[ 1 ]#.#row[ 2 ]#", "daniel", "proceeding-participants", body );
}

// key, proceeding, kind, day, time, place, who appears
for ( row in [
	[ "rossi1", "rossi", "directions", -60, "09:30", "Court 4A", "daniel" ], [ "rossi2", "rossi", "mediation", -10, "10:00", "Sample Mediation Rooms", "daniel" ], [ "rossi3", "rossi", "final_hearing", 34, "10:00", "Court 7", "daniel" ],
	[ "debt1", "debt", "directions", -21, "09:30", "Court 2", "owner" ], [ "debt2", "debt", "mention", 7, "09:30", "Court 2", "owner" ],
	[ "kaur1", "kaur", "conference", 5, "14:00", "By video", "owner" ]
] ) {
	make( "hearing." & row[ 1 ], "daniel", "hearings", { "proceedingId" : idOf( "case." & row[ 2 ] ), "kind" : row[ 3 ], "listedOn" : wd( row[ 4 ] ), "listedTime" : row[ 5 ], "location" : row[ 6 ], "judicialOfficer" : row[ 3 ] == "directions" ? "Registrar (sample)" : "", "appearingStaffId" : idOf( "staff." & row[ 7 ] ) } );
}
act( "heard.rossi1", "daniel", "hearings", idOf( "hearing.rossi1" ), "", { "status" : "heard", "outcome" : "Timetable set for evidence." } );
act( "heard.debt1", "owner", "hearings", idOf( "hearing.debt1" ), "", { "status" : "heard", "outcome" : "Defence to be filed." } );
act( "adjourn.rossi2", "daniel", "hearings", idOf( "hearing.rossi2" ), "adjourn", { "listedOn" : wd( 13 ), "listedTime" : "10:00", "reason" : "Mediator was ill." } );

make( "order.rossi", "daniel", "court-orders", { "proceedingId" : idOf( "case.rossi" ), "hearingId" : idOf( "hearing.rossi1" ), "madeOn" : wd( -60 ), "summary" : "Timetable for evidence", "kind" : "interlocutory", "judicialOfficer" : "Registrar (sample)", "orderText" : "1. Plaintiff's statements by the first date. 2. Defendant's statements by the second date. (Sample text.)", "sourceReference" : "Sealed copy, page 1" } );
make( "order.debt", "daniel", "court-orders", { "proceedingId" : idOf( "case.debt" ), "hearingId" : idOf( "hearing.debt1" ), "madeOn" : wd( -21 ), "summary" : "Defence to be filed", "kind" : "consent", "orderText" : "Defendant to file a defence. (Sample text.)" } );
make( "duty.rossi1", "daniel", "court-order-obligations", { "courtOrderId" : idOf( "order.rossi" ), "description" : "File and serve our last witness statement", "pageReference" : "Order 1", "obligedParty" : "us", "dueOn" : wd( 9 ), "dueTime" : "16:00" } );
act( "duty.rossi1.checked", "principal", "court-order-obligations", idOf( "duty.rossi1" ), "verify" );
act( "duty.rossi1.diary", "daniel", "court-order-obligations", idOf( "duty.rossi1" ), "schedule", { "matterId" : idOf( "matter.rossi" ) } );
make( "duty.rossi2", "daniel", "court-order-obligations", { "courtOrderId" : idOf( "order.rossi" ), "description" : "Defendant's statements", "pageReference" : "Order 2", "obligedParty" : "other_side", "dueOn" : wd( 23 ) } );
make( "duty.debt1", "daniel", "court-order-obligations", { "courtOrderId" : idOf( "order.debt" ), "description" : "Defence", "pageReference" : "Order 1", "obligedParty" : "other_side", "dueOn" : wd( 4 ) } );

for ( row in [
	[ "rossi1", "rossi", "Statement of claim", "us", "accepted", -100, -99 ], [ "rossi2", "rossi", "Defence", "other_side", "accepted", -72, -71 ], [ "rossi3", "rossi", "Expert report", "us", "lodged", -11, 0 ],
	[ "debt1", "debt", "Statement of claim", "us", "accepted", -55, -54 ], [ "debt2", "debt", "Affidavit of service", "us", "prepared", 0, 0 ]
] ) {
	body = { "proceedingId" : idOf( "case." & row[ 2 ] ), "documentTitle" : row[ 3 ], "filedBy" : row[ 4 ], "filingMethod" : "online", "status" : row[ 5 ] };
	if ( row[ 6 ] ) {
		body.append( { "lodgedOn" : wd( row[ 6 ] ), "courtReference" : "SAMPLE-F-" & uCase( row[ 1 ] ) } );
	}
	if ( row[ 7 ] ) {
		body[ "acceptedOn" ] = wd( row[ 7 ] );
	}
	make( "filing." & row[ 1 ], "daniel", "document-filings", body );
}
make( "served.rossi", "daniel", "document-services", { "proceedingId" : idOf( "case.rossi" ), "filingId" : idOf( "filing.rossi1" ), "documentTitle" : "Statement of claim", "serviceMethod" : "solicitor", "servedOn" : wd( -96 ), "servedOnId" : idOf( "contact.kestrel" ), "servedBy" : "Sofia Marino", "proofOfService" : "Email accepting service" } );
make( "served.debt", "daniel", "document-services", { "proceedingId" : idOf( "case.debt" ), "filingId" : idOf( "filing.debt1" ), "documentTitle" : "Statement of claim", "serviceMethod" : "personal", "servedOn" : wd( -50 ), "servedTime" : "18:20", "servedOnName" : "Isla Fraserdale", "servedBy" : "Sample Process Servers", "proofOfService" : "Affidavit to come" } );

/* ---------- deadlines ---------- */

// key, matter, title, kind, source, reference, due in days, who, remind days before
for ( row in [
	[ "nguyen", "nguyen", "Settlement", "contractual", "contract", "Contract, special condition 4", 12, "mei", 5 ],
	[ "finance", "nguyen", "Finance approval", "contractual", "contract", "Contract, clause 12", -35, "mei", 3 ],
	[ "harper", "harper", "Reply to the settlement offer", "other", "correspondence", "Letter from the other side", 4, "daniel", 2 ],
	[ "rossi", "rossi", "Hearing bundle", "court", "court_order", "Sample order, page 2", 27, "daniel", 7 ],
	[ "kaur", "kaur", "Position paper", "other", "correspondence", "Sample notice of listing", 3, "owner", 2 ],
	[ "lease", "lease", "Option to renew the lease", "contractual", "contract", "Current lease, clause 21", 16, "mei", 10 ],
	[ "debt", "debt", "Last day to start the claim (sample)", "limitation", "legislation", "Sample date, not worked out from any law", 240, "owner", 60 ],
	[ "sale", "sale", "Buyer's inspection period ends", "contractual", "contract", "Heads of agreement, item 6", -3, "principal", 5 ],
	[ "bennett", "bennett", "Accounts to the family", "other", "other", "Promised in our letter", 18, "owner", 7 ],
	[ "old", "supply", "Reply to the draft price list", "other", "correspondence", "Client's email", -8, "mei", 1 ]
] ) {
	make( "deadline." & row[ 1 ], "daniel", "deadlines", {
		"matterId" : idOf( "matter." & row[ 2 ] ), "title" : row[ 3 ], "kind" : row[ 4 ], "sourceType" : row[ 5 ], "sourceReference" : row[ 6 ], "dueOn" : wd( row[ 7 ] ),
		"responsibleStaffId" : idOf( "staff." & row[ 8 ] ), "remindDaysBefore" : row[ 9 ], "description" : "Sample date for the demo."
	} );
}
for ( name in [ "nguyen", "rossi", "lease", "debt", "sale" ] ) {
	act( "deadline.#name#.checked", "principal", "deadlines", idOf( "deadline." & name ), "verify" );
}
act( "deadline.finance.met", "mei", "deadlines", idOf( "deadline.finance" ), "complete" );
act( "deadline.old.gone", "mei", "deadlines", idOf( "deadline.old" ), "vacate", { "reason" : "The matter is on hold." } );
act( "deadline.harper.moved", "daniel", "deadlines", idOf( "deadline.harper" ), "reschedule", { "dueOn" : wd( 11 ), "reason" : "The other side gave us two more days." } );

/* ---------- diary ---------- */

// title, kind, day, from, to, place, matter, who
rows = [
	[ "Team meeting", "meeting", -14, "09:00", "09:45", "Boardroom", "", "principal" ], [ "First meeting with Fiona", "appointment", -36, "11:00", "12:00", "Sydney office", "fiona", "sofia" ],
	[ "Call with the building expert", "conference", -13, "15:00", "15:30", "Phone", "rossi", "daniel" ], [ "Site visit at the depot", "appointment", -8, "10:00", "13:00", "Wollongong", "sale", "principal" ],
	[ "Conference with Margaret", "appointment", -5, "14:00", "15:00", "Sydney office", "bennett", "owner" ], [ "Training: new trust form (sample)", "other", -2, "12:30", "13:30", "Online", "", "graham" ],
	[ "Client call", "appointment", 0, "11:30", "12:00", "Phone", "kaur", "owner" ], [ "Lease negotiation", "meeting", 1, "10:00", "11:30", "Parramatta office", "lease", "mei" ],
	[ "Team meeting", "meeting", 3, "09:00", "09:45", "Boardroom", "", "principal" ], [ "Conference with counsel", "conference", 6, "16:00", "17:30", "Counsel's rooms", "rossi", "daniel" ],
	[ "Sign the will", "appointment", 9, "13:00", "14:00", "Sydney office", "fiona", "sofia" ], [ "Settlement", "other", 12, "14:00", "15:00", "Online", "nguyen", "mei" ],
	[ "Codicil signing", "appointment", 15, "10:30", "11:00", "Sydney office", "ibrahim", "daniel" ], [ "Practice planning day", "meeting", 28, "09:00", "17:00", "Offsite", "", "principal" ]
];
for ( n = 1; n <= rows.len(); n++ ) {
	row  = rows[ n ];
	day  = row[ 3 ] == 0 ? TODAY : wd( row[ 3 ] );
	body = { "title" : row[ 1 ], "kind" : row[ 2 ], "startsOn" : day, "startsTime" : row[ 4 ], "endsOn" : day, "endsTime" : row[ 5 ], "location" : row[ 6 ], "staffId" : idOf( "staff." & row[ 8 ] ) };
	if ( len( row[ 7 ] ) ) {
		body[ "matterId" ] = idOf( "matter." & row[ 7 ] );
	}
	make( "diary." & n, "principal", "calendar-events", body );
}
</cfscript>
