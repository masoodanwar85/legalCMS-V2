<cfscript>
// Matters with their people, engagements and instructions. Included by DemoData.cfm.

NSW = queryExecute( "SELECT id FROM jurisdictions WHERE code = 'NSW'" ).id;

// key, title, days since opened, type, subtype, stage, responsible, description
for ( row in [
	[ "nguyen", "Nguyen-Vale: purchase of 27 Example Street, Marrickville", 85, "purchase", 1, 3, "mei", "House purchase with a building report. Settlement is booked." ],
	[ "harper", "Harperfield: property settlement", 202, "financial", 1, 2, "daniel", "House, savings and superannuation to divide." ],
	[ "parenting", "Harperfield: arrangements for the children", 198, "financial", 1, 1, "daniel", "Two children, aged 9 and 12." ],
	[ "rossi", "Rossifield v Kestrel Example Fitouts: defective fitout", 156, "dispute", 1, 3, "daniel", "Leaks after a cafe fitout. Claim for the cost of repairs." ],
	[ "kaur", "Kaurwood v Parcelwise Example Logistics: dismissal", 108, "dismissal", 1, 2, "owner", "Dismissed two days after a safety report." ],
	[ "lease", "Bluegum Bakery: renewal of the shop lease", 93, "agreement", 1, 2, "mei", "Landlord's new terms raise the rent and add a demolition clause." ],
	[ "supply", "Bluegum Bakery: wholesale supply terms", 68, "agreement", 0, 1, "mei", "Waiting for the client to choose a price list." ],
	[ "debt", "Harbourline v Fraserdale: unpaid building work", 128, "dispute", 2, 2, "owner", "Finished work, invoice not paid, customer says it was late." ],
	[ "sale", "Coastline Freight: sale of the Wollongong depot", 146, "agreement", 2, 2, "principal", "Sale of business, plant and staff to Parcelwise." ],
	[ "bennett", "Estate of Walter Bennettsmith", 138, "probate", 1, 4, "owner", "House, shares and savings. Will names his wife and son." ],
	[ "iannelli", "Estate of Rosa Iannellio", 66, "probate", 2, 2, "daniel", "No will found. Son is applying." ],
	[ "fiona", "O'Sullivale: will and powers of attorney", 38, "will", 1, 2, "sofia", "First will since her divorce." ],
	[ "ibrahim", "Ibrahimson: will and codicil", 398, "will", 1, 3, "daniel", "Will signed. A small change is being drafted." ],
	[ "chandra", "Chandravale: purchase of a unit in Parramatta", 187, "purchase", 2, 4, "mei", "Settled. Keys handed over." ],
	[ "loan", "O'Sullivale: family loan deed", 90, "agreement", 0, 3, "mei", "Deed signed by both." ]
] ) {
	body = {
		"enquiryId" : idOf( "enquiry." & row[ 1 ] ), "title" : row[ 2 ], "description" : row[ 8 ], "openedOn" : wd( -row[ 3 ] ),
		"practiceAreaId" : idOf( "area." & AREA_OF[ row[ 4 ] ] ), "matterTypeId" : idOf( "type." & row[ 4 ] ), "jurisdictionId" : NSW,
		"stageId" : idOf( "stage.#row[ 4 ]#.#row[ 6 ]#" ), "responsibleStaffId" : idOf( "staff." & row[ 7 ] )
	};
	if ( row[ 5 ] ) {
		body[ "matterSubtypeId" ] = idOf( "subtype.#row[ 4 ]#.#row[ 5 ]#" );
	}
	if ( listFind( "lease,supply", row[ 1 ] ) ) {
		body[ "matterGroupId" ] = idOf( "group.bluegum" );
	}
	if ( row[ 1 ] == "parenting" ) {
		body[ "parentMatterId" ] = idOf( "matter.harper" );
	}
	if ( row[ 1 ] == "nguyen" ) {
		body[ "customFields" ] = { "settlement_date" : wd( 12 ), "purchase_price" : "1185000", "finance" : "Loan approved", "referred_by" : "A former client" };
	}
	if ( row[ 1 ] == "chandra" ) {
		body[ "customFields" ] = { "settlement_date" : wd( -28 ), "purchase_price" : "642000", "finance" : "Cash" };
	}
	make( "matter." & row[ 1 ], "principal", "matters", body );
}

for ( row in [
	[ "nguyen", "sofia", "paralegal" ], [ "nguyen", "principal", "supervisor" ], [ "harper", "principal", "supervisor" ], [ "rossi", "sofia", "paralegal" ],
	[ "rossi", "principal", "supervisor" ], [ "kaur", "daniel", "lawyer" ], [ "kaur", "sofia", "paralegal" ], [ "debt", "sofia", "paralegal" ], [ "debt", "daniel", "lawyer" ],
	[ "sale", "mei", "lawyer" ], [ "bennett", "sofia", "paralegal" ], [ "bennett", "principal", "supervisor" ], [ "iannelli", "sofia", "paralegal" ], [ "fiona", "daniel", "supervisor" ],
	[ "lease", "principal", "supervisor" ]
] ) {
	make( "team.#row[ 1 ]#.#row[ 2 ]#", "principal", "matter-team-members", { "matterId" : idOf( "matter." & row[ 1 ] ), "staffId" : idOf( "staff." & row[ 2 ] ), "role" : row[ 3 ] } );
}

for ( row in [
	[ "nguyen", "tallow", "other_party", "Seller", "" ], [ "nguyen", "quill", "other_party_solicitor", "For the seller", "QEL 2201" ], [ "nguyen", "lender", "other", "Lender", "Loan 0001" ],
	[ "harper", "harperj", "other_party", "", "" ], [ "rossi", "kestrel", "other_party", "Builder", "" ], [ "rossi", "quill", "other_party_solicitor", "For the builder", "QEL 2187" ],
	[ "rossi", "wells", "barrister", "Briefed for the hearing", "" ], [ "rossi", "doyle", "expert", "Building report", "Report 14" ], [ "kaur", "parcel", "other_party", "Former employer", "" ],
	[ "lease", "tallow", "other_party", "Landlord", "" ], [ "sale", "parcel", "other_party", "Buyer", "" ], [ "bennett", "peter", "beneficiary", "Son", "" ],
	[ "bennett", "margaret", "executor", "Wife", "" ]
] ) {
	make( "participant.#row[ 1 ]#.#row[ 2 ]#", "principal", "matter-participants", { "matterId" : idOf( "matter." & row[ 1 ] ), "contactId" : idOf( "contact." & row[ 2 ] ), "role" : row[ 3 ], "description" : row[ 4 ], "reference" : row[ 5 ] } );
}

make( "coclient.lease", "principal", "matter-clients", { "matterId" : idOf( "matter.lease" ), "clientId" : idOf( "client.rossi" ), "isPrimary" : false } );
make( "related.bluegum", "principal", "matter-relationships", { "matterId" : idOf( "matter.lease" ), "relatedMatterId" : idOf( "matter.supply" ), "note" : "Same client" } );
make( "related.estate", "principal", "matter-relationships", { "matterId" : idOf( "matter.iannelli" ), "relatedMatterId" : idOf( "matter.rossi" ), "note" : "Same person instructs us" } );

// An ethical wall on the family matters. The owner is let in, so they still see everything
// and can still export the firm. Accounts is let in to bill.
for ( name in [ "harper", "parenting" ] ) {
	act( "restrict." & name, "principal", "matters", idOf( "matter." & name ), "restrict" );
	for ( who in [ "owner", "daniel", "graham" ] ) {
		make( "wall.#name#.#who#", "principal", "matter-access", {
			"matterId" : idOf( "matter." & name ), "userId" : who == "owner" ? seed.users.owner : idOf( "user." & who ), "access" : "allow", "reason" : "Works on the matter"
		} );
	}
}
make( "wall.sale.sofia", "principal", "matter-access", { "matterId" : idOf( "matter.sale" ), "userId" : idOf( "user.sofia" ), "access" : "deny", "reason" : "Sample wall: used to work for the buyer" } );

act( "hold.supply", "mei", "matters", idOf( "matter.supply" ), "", { "status" : "on_hold" } );

make( "legalhold.rossi", "principal", "legal-holds", { "matterId" : idOf( "matter.rossi" ), "reason" : "Keep every email and photo until the case ends." } );
make( "legalhold.debt", "principal", "legal-holds", { "matterId" : idOf( "matter.debt" ), "reason" : "Keep site diaries while they are being copied." } );
act( "legalhold.debt.off", "principal", "legal-holds", idOf( "legalhold.debt" ), "release", { "reason" : "Diaries copied." } );

/* ---------- engagements and instructions ---------- */

// matter, client, days ago, scope, not included
for ( row in [
	[ "nguyen", "nguyen", 84, "Review the contract, exchange and settle.", "Tax and building advice." ],
	[ "harper", "harpert", 200, "Advise on and negotiate a property settlement.", "A contested hearing." ],
	[ "rossi", "rossi", 154, "Run the claim up to and including the hearing.", "Any appeal." ],
	[ "kaur", "kaur", 106, "Advise and appear at conciliation.", "A hearing, if there is one." ],
	[ "lease", "bluegum", 92, "Review and negotiate the new lease.", "Advice on the rent itself." ],
	[ "debt", "harbourline", 126, "Recover the unpaid invoice.", "" ],
	[ "sale", "coastline", 145, "Draft and negotiate the sale agreement.", "Tax advice." ],
	[ "bennett", "margaret", 137, "Obtain a grant and help run the estate.", "Any dispute about the will." ],
	[ "chandra", "chandra", 186, "Review the contract, exchange and settle.", "" ]
] ) {
	make( "engagement." & row[ 1 ], "principal", "engagements", { "title" : "Costs letter and scope of work", "scope" : row[ 4 ], "exclusions" : row[ 5 ], "matterIds" : [ idOf( "matter." & row[ 1 ] ) ] } );
	act( "engaged." & row[ 1 ], "principal", "engagements", idOf( "engagement." & row[ 1 ] ), "accept", {
		"clientId" : idOf( "client." & row[ 2 ] ), "acceptedOn" : wd( -row[ 3 ] ), "acceptanceMethod" : row[ 1 ] == "kaur" ? "electronic_signature" : "signed",
		"evidenceNote" : "Signed copy on file"
	} );
}
// Not accepted yet, replaced by a newer one, and finished.
make( "engagement.fiona", "principal", "engagements", { "title" : "Costs letter and scope of work", "scope" : "Prepare a will and two powers of attorney.", "matterIds" : [ idOf( "matter.fiona" ) ] } );
make( "engagement.lease2", "principal", "engagements", { "title" : "Wider scope of work", "scope" : "Review and negotiate the new lease and a deed for the old one.", "matterIds" : [ idOf( "matter.lease" ) ], "replacesEngagementId" : idOf( "engagement.lease" ) } );
act( "finished.chandra", "principal", "engagements", idOf( "engagement.chandra" ), "finish", { "reason" : "Settled and reported.", "endedOn" : wd( -26 ) } );

// key, matter, client, days ago, how, by, words, replaces
for ( row in [
	[ "nguyen1", "nguyen", "nguyen", 60, "phone", "Linh Nguyen-Vale", "Offer 1,185,000 and ask for a longer settlement.", "" ],
	[ "nguyen2", "nguyen", "nguyen", 20, "email", "Linh Nguyen-Vale", "Keep the settlement date. She has given notice on her flat.", "nguyen1" ],
	[ "harper1", "harper", "harpert", 90, "in_person", "Thomas Harperfield", "Will accept half the house and keep his own superannuation.", "" ],
	[ "rossi1", "rossi", "rossi", 120, "in_person", "Marco Rossifield", "Go ahead with the claim. Will settle for the full repair cost.", "" ],
	[ "kaur1", "kaur", "kaur", 30, "video", "Simran Kaurwood", "Wants a reference as well as money.", "" ],
	[ "lease1", "lease", "bluegum", 35, "email", "Marco Rossifield", "Will not agree to the demolition clause.", "" ],
	[ "sale1", "sale", "coastline", 44, "phone", "A director", "Staff entitlements must move to the buyer.", "" ],
	[ "bennett1", "bennett", "margaret", 75, "in_person", "Margaret Bennettsmith", "Sell the shares. Peter is to have the car.", "" ]
] ) {
	body = { "matterId" : idOf( "matter." & row[ 2 ] ), "clientId" : idOf( "client." & row[ 3 ] ), "givenOn" : wd( -row[ 4 ] ), "givenHow" : row[ 5 ], "givenByName" : row[ 6 ], "instruction" : row[ 7 ] };
	if ( len( row[ 8 ] ) ) {
		body[ "supersedesInstructionId" ] = idOf( "instruct." & row[ 8 ] );
	}
	make( "instruct." & row[ 1 ], "principal", "instructions", body );
}

for ( row in [
	[ "nguyen", "mei", "Building report is fine", "Minor damp in the laundry. Client is happy to go on." ],
	[ "rossi", "daniel", "Expert's report arrived", "Says the membrane was never laid. Copy sent to counsel." ],
	[ "kaur", "owner", "Call with the employer", "They will come to conciliation. No offer yet." ],
	[ "bennett", "sofia", "Bank has closed the account", "Funds are on their way." ],
	[ "debt", "owner", "Customer rang", "Says he will pay half. Told him to put it in writing." ],
	[ "sale", "mei", "Buyer wants one more inspection", "Booked for next week." ]
] ) {
	make( "filenote." & row[ 1 ], row[ 2 ], "matter-events", { "matterId" : idOf( "matter." & row[ 1 ] ), "summary" : row[ 3 ], "body" : row[ 4 ] } );
}
</cfscript>
