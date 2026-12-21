<cfscript>
// A few records of the second firm's own, to show that neither firm sees the other's. Included by DemoData.cfm.

make( "office", "owner", "offices", { "name" : "Newcastle" } );
make( "job", "owner", "job-titles", { "name" : "Principal" } );
make( "staff", "owner", "staff", { "firstName" : "Casey", "lastName" : "Thornbury-Lane", "initials" : "CT", "email" : "owner@second.invalid", "phone" : "02 5550 0051", "isFeeEarner" : true, "startedOn" : d( -900 ), "jobTitleId" : idOf( "job" ), "userId" : seed.users.owner, "officeIds" : [ idOf( "office" ) ], "primaryOfficeId" : idOf( "office" ) } );
muteReminders( "owner", seed.users.owner );
make( "rate", "owner", "billing-rates", { "staffId" : idOf( "staff" ), "effectiveFrom" : d( -200 ), "hourlyRate" : "380.00", "note" : "Sample rate" } );
make( "area", "owner", "practice-areas", { "name" : "Property", "code" : "PROP" } );
make( "type", "owner", "matter-types", { "name" : "Residential sale", "practiceAreaId" : idOf( "area" ) } );
make( "stage", "owner", "matter-stages", { "name" : "Contract out", "matterTypeId" : idOf( "type" ), "sortOrder" : 10 } );

for ( row in [
	[ "vera", "Vera", "Millstreamer", "6 Example Close", "Hamilton", "0491 573 770", "sale", "Millstreamer: sale of 6 Example Close", 40 ],
	[ "hugo", "Hugo", "Brackenfield", "21 Sample Terrace", "Merewether", "0491 573 087", "sale", "Brackenfield: sale of a beach unit", 15 ],
	[ "ada", "Ada", "Loxworthy", "4 Placeholder Mews", "Newcastle", "0491 574 118", "", "", 0 ]
] ) {
	make( "contact." & row[ 1 ], "owner", "contacts", {
		"kind" : "individual", "individual" : { "givenNames" : row[ 2 ], "familyName" : row[ 3 ] }, "notes" : "Made-up person for the demo.",
		"addresses" : [ { "kind" : "residential", "line1" : row[ 4 ], "suburb" : row[ 5 ], "state" : "NSW", "postcode" : "2300" } ],
		"emails" : [ { "kind" : "personal", "email" : "#row[ 1 ]#@contacts.invalid" } ], "phones" : [ { "kind" : "mobile", "number" : row[ 6 ] } ]
	} );
	if ( !len( row[ 7 ] ) ) {
		continue;
	}
	make( "client." & row[ 1 ], "owner", "clients", { "contactId" : idOf( "contact." & row[ 1 ] ), "openedOn" : wd( -row[ 9 ] ) } );
	enquiryKey = "enquiry." & row[ 1 ];
	make( enquiryKey, "owner", "enquiries", {
		"receivedAt" : wd( -row[ 9 ] ) & " 09:15", "source" : "phone", "summary" : "Selling a home.", "practiceAreaId" : idOf( "area" ), "matterTypeId" : idOf( "type" ), "assignedStaffId" : idOf( "staff" ),
		"parties" : [ { "role" : "prospective_client", "kind" : "individual", "contactId" : idOf( "contact." & row[ 1 ] ), "givenNames" : row[ 2 ], "familyName" : row[ 3 ] } ]
	} );
	act( enquiryKey & ".check", "owner", "enquiries", idOf( enquiryKey ), "check" );
	if ( !has( enquiryKey & ".decided" ) ) {
		checkId = queryExecute(
			"SELECT id FROM conflict_checks WHERE firm_id = :firmId AND enquiry_id = :enquiryId ORDER BY id DESC LIMIT 1",
			{ firmId : { value : seed.firmId, cfsqltype : "cf_sql_bigint" }, enquiryId : { value : idOf( enquiryKey ), cfsqltype : "cf_sql_bigint" } }
		).id;
		act( enquiryKey & ".decided", "owner", "conflict-checks", checkId, "decide", { "outcome" : "no_conflict", "reasons" : "Only the client's own record was found." } );
	}
	act( enquiryKey & ".accepted", "owner", "enquiries", idOf( enquiryKey ), "accept" );
	matterKey = "matter." & row[ 1 ];
	make( matterKey, "owner", "matters", { "enquiryId" : idOf( enquiryKey ), "title" : row[ 8 ], "openedOn" : wd( 1 - row[ 9 ] ), "practiceAreaId" : idOf( "area" ), "matterTypeId" : idOf( "type" ), "stageId" : idOf( "stage" ), "responsibleStaffId" : idOf( "staff" ) } );
	make( matterKey & ".task", "owner", "tasks", { "matterId" : idOf( matterKey ), "title" : "Send the contract to the agent", "dueOn" : wd( 2 ), "assigneeStaffId" : idOf( "staff" ) } );
	make( matterKey & ".meeting", "owner", "calendar-events", { "title" : "Call " & row[ 2 ], "kind" : "appointment", "startsOn" : wd( 3 ), "startsTime" : "11:00", "endsOn" : wd( 3 ), "endsTime" : "11:30", "matterId" : idOf( matterKey ), "staffId" : idOf( "staff" ) } );
	make( matterKey & ".time", "owner", "time-entries", { "matterId" : idOf( matterKey ), "workDate" : wd( -3 ), "durationMinutes" : 60, "staffId" : idOf( "staff" ), "chargeable" : true, "description" : "Preparing the contract" } );
}
upload( "document.vera", "owner", "documents", { "matterId" : idOf( "matter.vera" ), "title" : "Draft contract", "kind" : "draft", "category" : "Contracts" }, "Draft contract.pdf", [ "Sale of 6 Example Close, Hamilton." ] );
make( "invoice.vera", "owner", "invoices", { "matterId" : idOf( "matter.vera" ), "billToClientId" : idOf( "client.vera" ), "dueOn" : d( 14 ), "includeUnbilled" : true, "notes" : "Sample invoice. Do not pay." } );
</cfscript>
