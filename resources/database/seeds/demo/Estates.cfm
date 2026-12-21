<cfscript>
// Wills, safe custody and two estates. Included by DemoData.cfm.

make( "will.fiona", "sofia", "wills", {
	"matterId" : idOf( "matter.fiona" ), "clientId" : idOf( "client.fiona" ), "testatorName" : "Fiona Clare O'Sullivale", "kind" : "will",
	"background" : "Divorced. No children. Two nieces.", "funeralWishes" : "Cremation, small gathering.",
	"appointments" : [ { "role" : "executor", "personName" : "Maeve O'Sullivale", "note" : "Sister" }, { "role" : "substitute_executor", "personName" : "Demo Law Firm" } ],
	"gifts" : [ { "kind" : "item", "recipientName" : "Maeve O'Sullivale", "description" : "The piano" }, { "kind" : "money", "recipientName" : "Sample Animal Shelter", "description" : "A gift of money", "amount" : "5000.00" } ],
	"residue" : [ { "recipientName" : "Niamh Fairweatherly", "shareNumerator" : 1, "shareDenominator" : 2, "ifFails" : "To her sister" }, { "recipientName" : "Orla Fairweatherly", "shareNumerator" : 1, "shareDenominator" : 2, "ifFails" : "To her sister" } ]
} );
act( "will.fiona.document", "sofia", "wills", idOf( "will.fiona" ), "generate", { "templateId" : idOf( "template.will" ), "title" : "Draft will" } );

ibrahim = {
	"matterId" : idOf( "matter.ibrahim" ), "clientId" : idOf( "client.ibrahim" ), "testatorName" : "Yusuf Ibrahimson", "kind" : "will", "background" : "Married, one son.",
	"appointments" : [ { "role" : "executor", "personName" : "Leila Ibrahimson", "note" : "Wife" } ], "gifts" : [],
	"residue" : [ { "recipientName" : "Leila Ibrahimson", "shareNumerator" : 1, "shareDenominator" : 1, "ifFails" : "To their son" } ]
};
make( "will.ibrahim.old", "daniel", "wills", ibrahim );
make( "will.ibrahim", "daniel", "wills", ibrahim );
for ( row in [ [ "will.ibrahim.old", 390 ], [ "will.ibrahim", 350 ] ] ) {
	act( row[ 1 ] & ".approved", "principal", "wills", idOf( row[ 1 ] ), "approve", { "note" : "Read with the client. No gifts on purpose." } );
	act( row[ 1 ] & ".signed", "daniel", "wills", idOf( row[ 1 ] ), "sign", { "signedOn" : wd( -row[ 2 ] ), "signedAtPlace" : "Sydney office", "witnessNames" : "Hannah Leeds and Sofia Marino", "signingNote" : "Sample record" } );
}
act( "will.ibrahim.old.gone", "daniel", "wills", idOf( "will.ibrahim.old" ), "retire", { "reason" : "Replaced by a newer will.", "retiredOn" : wd( -350 ) } );
act( "will.ibrahim.original", "daniel", "wills", idOf( "will.ibrahim" ), "original", { "documentId" : idOf( "document.ibwill" ) } );
codicil = duplicate( ibrahim );
codicil.append( { "kind" : "codicil", "background" : "Adds a gift to a grandchild.", "residue" : [], "gifts" : [ { "kind" : "money", "recipientName" : "Zara Ibrahimson", "description" : "A gift of money", "amount" : "10000.00" } ] } );
make( "will.codicil", "daniel", "wills", codicil );

for ( row in [
	[ "ibrahim", "ibrahim", "Signed will", "Yusuf Ibrahimson", "P-0001", "Strongroom, shelf 1", 349 ], [ "bennett", "bennett", "Original will of Walter Bennettsmith", "Margaret Bennettsmith", "P-0002", "Strongroom, shelf 2", 138 ],
	[ "chandra", "chandra", "Purchase papers", "Arjun Chandravale", "P-0003", "Strongroom, shelf 2", 60 ]
] ) {
	body = { "matterId" : idOf( "matter." & row[ 2 ] ), "kind" : row[ 1 ] == "chandra" ? "deed" : "will", "description" : row[ 3 ], "ownerName" : row[ 4 ], "packetReference" : row[ 5 ], "location" : row[ 6 ], "receivedOn" : wd( -row[ 7 ] ), "receivedFrom" : row[ 4 ] };
	if ( row[ 1 ] == "ibrahim" ) {
		body[ "willId" ] = idOf( "will.ibrahim" );
	}
	make( "custody." & row[ 1 ], "sofia", "custody-records", body );
}
act( "custody.chandra.out", "sofia", "custody-records", idOf( "custody.chandra" ), "release", { "releasedOn" : wd( -26 ), "releasedTo" : "Arjun Chandravale", "releaseAuthority" : "Signed request" } );

/* ---------- Walter Bennettsmith: granted, part paid out ---------- */

make( "estate.bennett", "owner", "estates", { "matterId" : idOf( "matter.bennett" ), "contactId" : idOf( "contact.walter" ), "dateOfDeath" : d( -150 ), "lastAddress" : "7 Sample Crescent, Katoomba NSW 2780", "willBasis" : "will", "willDated" : d( -2400 ), "note" : "Original will held." } );
make( "apply.bennett", "sofia", "probate-applications", { "estateId" : idOf( "estate.bennett" ), "grantKind" : "probate", "applicantNames" : "Margaret Bennettsmith", "courtName" : "Sample Probate Registry (demo)", "noticePublishedOn" : wd( -128 ), "noticeReference" : "SAMPLE-NOTICE-1" } );
act( "apply.bennett.lodged", "sofia", "probate-applications", idOf( "apply.bennett" ), "lodge", { "lodgedOn" : wd( -110 ), "courtReference" : "SAMPLE/P/0001" } );
make( "requisition.bennett", "sofia", "probate-requisitions", { "applicationId" : idOf( "apply.bennett" ), "raisedOn" : wd( -104 ), "respondBy" : wd( -90 ), "details" : "Explain the staple marks on the will. (Sample)" } );
act( "requisition.bennett.answered", "sofia", "probate-requisitions", idOf( "requisition.bennett" ), "answer", { "answeredOn" : wd( -99 ), "answer" : "Affidavit filed: a photocopy was taken." } );
make( "grant.bennett", "owner", "probate-grants", { "estateId" : idOf( "estate.bennett" ), "applicationId" : idOf( "apply.bennett" ), "grantKind" : "probate", "grantedOn" : wd( -94 ), "grantedTo" : "Margaret Bennettsmith", "courtName" : "Sample Probate Registry (demo)", "grantReference" : "SAMPLE/G/0001" } );

for ( row in [
	[ "house", "real_property", "House at Katoomba", "920000.00", "Sample valuer" ], [ "savings", "bank_account", "Savings account", "84250.00", "Bank letter" ], [ "shares", "shares", "Shares in two listed companies", "46300.00", "Broker's letter" ],
	[ "car", "vehicle", "2016 station wagon", "14500.00", "Dealer's estimate" ], [ "super", "superannuation", "Superannuation, paid to Margaret by the fund", "132000.00", "Fund letter" ]
] ) {
	make( "asset." & row[ 1 ], "sofia", "estate-assets", { "estateId" : idOf( "estate.bennett" ), "kind" : row[ 2 ], "description" : row[ 3 ], "reference" : "SAMPLE-" & uCase( row[ 1 ] ), "inEstate" : row[ 1 ] != "super", "ownershipNote" : row[ 1 ] == "super" ? "Paid direct by the fund (sample)" : "" } );
	if ( !has( "value." & row[ 1 ] ) ) {
		api( "sofia", "POST", "estate-assets/#idOf( 'asset.' & row[ 1 ] )#/value", { "valuedOn" : d( -150 ), "basis" : "date_of_death", "source" : row[ 5 ], "amount" : row[ 4 ] }, "value." & row[ 1 ] );
		note( "value." & row[ 1 ], 0 );
	}
}
for ( row in [ [ "funeral", "Sample Funerals", "Funeral", "9800.00", "accepted", "" ], [ "council", "Sample Council", "Rates", "1240.00", "accepted", "" ], [ "card", "Sample Bank (demo)", "Credit card", "615.20", "claimed", "" ], [ "gardener", "A gardener", "Claimed for work never done", "900.00", "rejected", "No record of the work." ] ] ) {
	make( "debt." & row[ 1 ], "sofia", "estate-liabilities", { "estateId" : idOf( "estate.bennett" ), "creditorName" : row[ 2 ], "description" : row[ 3 ], "amount" : row[ 4 ], "status" : row[ 5 ], "note" : row[ 6 ] } );
}
for ( row in [ [ "margaret", "The house and half of what is left" ], [ "peter", "The car and half of what is left" ] ] ) {
	make( "entitled." & row[ 1 ], "sofia", "estate-entitlements", { "estateId" : idOf( "estate.bennett" ), "contactId" : idOf( "contact." & row[ 1 ] ), "entitlement" : row[ 2 ], "basis" : "will", "sourceNote" : "Sample will, clause 4" } );
	act( "entitled.#row[ 1 ]#.checked", "principal", "estate-entitlements", idOf( "entitled." & row[ 1 ] ), "verify" );
}

/** An entry in the estate's own account. */
function post( required string key, required string kind, required numeric daysAgo, required string amount, required string words, struct extra = {} ){
	var body = { "estateId" : idOf( "estate.bennett" ), "kind" : arguments.kind, "journalDate" : wd( -arguments.daysAgo ), "amount" : arguments.amount, "description" : arguments.words };
	structAppend( body, arguments.extra );
	make( "journal." & arguments.key, "owner", "estate-journals", body );
}
if ( !has( "estate.posted" ) ) {
	post( "savings", "realisation", 85, "84250.00", "Savings account closed", { "assetId" : idOf( "asset.savings" ), "counterpartyName" : "Sample Bank (demo)" } );
	post( "interest", "income", 85, "118.40", "Interest to the closing date", { "counterpartyName" : "Sample Bank (demo)" } );
	post( "funeral", "liability_payment", 80, "9800.00", "Funeral paid", { "liabilityId" : idOf( "debt.funeral" ) } );
	post( "valuer", "expense", 70, "605.00", "House valuation", { "counterpartyName" : "Sample Valuers" } );
	post( "valuer2", "expense", 69, "605.00", "House valuation", { "counterpartyName" : "Sample Valuers" } );
	act( "journal.valuer2.back", "owner", "estate-journals", idOf( "journal.valuer2" ), "reverse", { "reason" : "Entered twice.", "reversedOn" : wd( -68 ) } );
	post( "shares", "realisation", 44, "47120.00", "Shares sold", { "assetId" : idOf( "asset.shares" ), "counterpartyName" : "Sample Brokers" } );
	note( "estate.posted", 0 );
}
if ( !has( "transfer.car" ) ) {
	api( "owner", "POST", "estate-assets/#idOf( 'asset.car' )#/transfer", { "entitlementId" : idOf( "entitled.peter" ), "amount" : "14500.00", "journalDate" : wd( -20 ), "version" : versionOf( "estate-assets", idOf( "asset.car" ) ) }, "transfer.car" );
	note( "transfer.car", 0 );
}
make( "plan.first", "owner", "estate-distribution-plans", { "estateId" : idOf( "estate.bennett" ), "title" : "First payment", "reserveAmount" : "20000.00", "reserveReason" : "Tax and final bills", "lines" : [ { "entitlementId" : idOf( "entitled.margaret" ), "amount" : "40000.00" }, { "entitlementId" : idOf( "entitled.peter" ), "amount" : "40000.00" } ] } );
act( "plan.first.approved", "principal", "estate-distribution-plans", idOf( "plan.first" ), "approve", { "note" : "Checked against the account." } );
if ( !has( "paid.margaret" ) ) {
	planLines = api( "owner", "GET", "estates/" & idOf( "estate.bennett" ) ).plans[ 1 ].lines;
	make( "paid.margaret", "owner", "estate-journals", { "estateId" : idOf( "estate.bennett" ), "kind" : "distribution", "distributionLineId" : planLines[ 1 ].id, "journalDate" : REAL_DAY, "amount" : "40000.00", "description" : "First payment" } );
}
make( "plan.final", "owner", "estate-distribution-plans", { "estateId" : idOf( "estate.bennett" ), "title" : "Final payment (draft)", "reserveAmount" : "0.00", "lines" : [ { "entitlementId" : idOf( "entitled.margaret" ), "amount" : "9000.00" }, { "entitlementId" : idOf( "entitled.peter" ), "amount" : "9000.00" } ] } );

/* ---------- Rosa Iannellio: waiting on the registry ---------- */

make( "estate.iannelli", "daniel", "estates", { "matterId" : idOf( "matter.iannelli" ), "contactId" : idOf( "contact.rosa" ), "dateOfDeath" : d( -75 ), "lastAddress" : "102 Sample Street, Leichhardt NSW 2040", "willBasis" : "no_will", "note" : "Will searches still coming back." } );
make( "apply.iannelli", "sofia", "probate-applications", { "estateId" : idOf( "estate.iannelli" ), "grantKind" : "administration", "applicantNames" : "Marco Rossifield", "courtName" : "Sample Probate Registry (demo)", "noticePublishedOn" : wd( -40 ), "noticeReference" : "SAMPLE-NOTICE-2" } );
act( "apply.iannelli.lodged", "sofia", "probate-applications", idOf( "apply.iannelli" ), "lodge", { "lodgedOn" : wd( -12 ), "courtReference" : "SAMPLE/P/0002" } );
make( "requisition.iannelli", "sofia", "probate-requisitions", { "applicationId" : idOf( "apply.iannelli" ), "raisedOn" : wd( -5 ), "respondBy" : wd( 9 ), "details" : "File the family tree and the death certificate. (Sample)" } );
act( "requisition.iannelli.diary", "sofia", "probate-requisitions", idOf( "requisition.iannelli" ), "deadline", { "matterId" : idOf( "matter.iannelli" ), "remindDaysBefore" : 3 } );
make( "asset.flat", "sofia", "estate-assets", { "estateId" : idOf( "estate.iannelli" ), "kind" : "real_property", "description" : "Flat above the bakery", "inEstate" : true } );
make( "asset.everyday", "sofia", "estate-assets", { "estateId" : idOf( "estate.iannelli" ), "kind" : "bank_account", "description" : "Everyday account", "inEstate" : true } );
make( "debt.hospital", "sofia", "estate-liabilities", { "estateId" : idOf( "estate.iannelli" ), "creditorName" : "Sample Hospital", "description" : "Final account", "amount" : "720.00", "status" : "claimed" } );
make( "entitled.marco", "sofia", "estate-entitlements", { "estateId" : idOf( "estate.iannelli" ), "contactId" : idOf( "contact.rossi" ), "entitlement" : "To be confirmed", "basis" : "intestacy", "sourceNote" : "Sample note: not checked yet" } );
</cfscript>
