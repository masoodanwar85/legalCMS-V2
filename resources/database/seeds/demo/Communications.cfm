<cfscript>
// Emails, phone calls and file notes. Included by DemoData.cfm.

// Demo roles made before these permissions existed are given them, once.
for ( who in [ "principal", "solicitor", "paralegal" ] ) {
	if ( !has( "communications." & who ) ) {
		held = api( "owner", "GET", "roles/" & idOf( "role." & who ) ).permissions;
		for ( needed in [ "communications.view", "communications.manage" ] ) {
			if ( !held.findNoCase( needed ) ) {
				held.append( needed );
			}
		}
		api( "owner", "PATCH", "roles/" & idOf( "role." & who ), { "permissions" : held }, "communications." & who );
		note( "communications." & who, 0 );
	}
}

// key, matter, who, kind, direction, when, minutes, who it was with, subject, body
for ( row in [
	[ "rossi1", "rossi", "daniel", "file_note", "", wd( -40 ) & " 10:00", "", "rossi", "First meeting", "Marco brought photographs of the water on the cafe floor. I explained that we need an expert before we claim, what that costs, and that he may not recover all of it. He wants to go ahead." ],
	[ "rossi2", "rossi", "sofia", "call", "outgoing", wd( -21 ) & " 14:20", 8, "rossi", "Access for the expert", "Asked when the expert can see the cafe. He said any Monday, when it is closed." ],
	[ "rossi3", "rossi", "daniel", "call", "incoming", wd( -6 ) & " 09:45", 17, "rossi", "What happens next", "He asked if he can fix the floor now. I advised him to wait until the other side's expert has seen it, and to keep every receipt. He agreed to wait two weeks." ],
	[ "nguyen1", "nguyen", "sofia", "call", "incoming", wd( -8 ) & " 11:10", 6, "nguyen", "Settlement date", "Linh can settle any day but Friday." ],
	[ "fiona1", "fiona", "sofia", "file_note", "", wd( -12 ) & " 15:30", "", "fiona", "Will instructions", "Saw her alone. She gave her own reasons for leaving everything to her nieces, and named her sister as executor." ]
] ) {
	body = {
		"matterId"     : idOf( "matter." & row[ 2 ] ),
		"kind"         : row[ 4 ],
		"occurredAt"   : row[ 6 ],
		"subject"      : row[ 9 ],
		"body"         : row[ 10 ],
		"participants" : [ { "role" : row[ 4 ] == "call" ? "spoke_with" : "present", "contactId" : idOf( "contact." & row[ 8 ] ) } ]
	};
	if ( row[ 4 ] == "call" ) {
		body[ "direction" ]       = row[ 5 ];
		body[ "durationMinutes" ] = row[ 7 ];
	}
	make( "communication." & row[ 1 ], row[ 3 ], "communications", body );
}

// An email saved from its file, with an attachment.
emailDay = dateFormat( parseDateTime( wd( -4 ) ), "d mmm yyyy" );
upload( "communication.rossi4", "daniel", "communication-emails", { "matterId" : idOf( "matter.rossi" ) }, "Photos and receipts.eml", [
	"From: Marco Rossifield <marco@rossi-sample.example>",
	"To: Daniel <daniel@demo.localhost>",
	"Date: #emailDay# 16:05:00 +1000",
	"Subject: Receipts so far",
	"Message-ID: <demo-receipts@rossi-sample.example>",
	"MIME-Version: 1.0",
	"Content-Type: multipart/mixed; boundary=demo-part",
	"",
	"--demo-part",
	"Content-Type: text/plain; charset=utf-8",
	"",
	"Hi Daniel,",
	"",
	"Here is the list of what I have paid for so far. I have not touched the floor, as you said.",
	"",
	"Marco",
	"--demo-part",
	"Content-Type: text/csv; name=""Receipts.csv""",
	"Content-Disposition: attachment; filename=""Receipts.csv""",
	"",
	"item,paid",
	"Drying fans,480.00",
	"Plumber,310.50",
	"--demo-part--"
] );
</cfscript>
