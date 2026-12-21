<cfscript>
// Files, versions, approvals and generated letters. Included by DemoData.cfm.

// key, matter, title, kind, category, file, who, lines
for ( row in [
	[ "contract", "nguyen", "Contract for sale", "received", "Contracts", "Contract for sale.pdf", "sofia", [ "Between Tallowood Sample Property Trust and Linh Nguyen-Vale.", "Property: 27 Example Street, Marrickville.", "Price: 1,185,000." ] ],
	[ "building", "nguyen", "Building report", "received", "Reports", "Building report.pdf", "sofia", [ "Minor damp in the laundry.", "No structural defects seen." ] ],
	[ "disclosure", "harper", "Bank statements summary", "evidence", "Disclosure", "Bank statements summary.csv", "daniel", [ "account,balance", "Everyday,8420.15", "Savings,61200.00" ] ],
	[ "offer", "harper", "Settlement offer", "draft", "Letters", "Settlement offer.docx", "daniel", [ "Our client offers to divide the sale price of the house equally." ] ],
	[ "claim", "rossi", "Statement of claim", "executed", "Pleadings", "Statement of claim.pdf", "daniel", [ "The plaintiff engaged the defendant to fit out a cafe.", "Water came in after the first rain." ] ],
	[ "statement", "rossi", "Statement of Marco Rossifield", "draft", "Evidence", "Statement of Marco Rossifield.docx", "daniel", [ "I run the cafe at 102 Sample Street.", "I first saw water on the floor in winter." ] ],
	[ "expert", "rossi", "Expert report", "evidence", "Evidence", "Expert report.pdf", "sofia", [ "The waterproof membrane was not laid.", "Estimated repair cost: 48,600." ] ],
	[ "dismissal", "kaur", "Dismissal letter", "received", "Employer documents", "Dismissal letter.pdf", "sofia", [ "Your employment ends today." ] ],
	[ "lease", "lease", "Draft lease from the landlord", "received", "Lease", "Draft lease.docx", "mei", [ "Clause 21: option to renew.", "Clause 34: demolition." ] ],
	[ "demand", "debt", "Letter of demand", "correspondence", "Letters", "Letter of demand.docx", "sofia", [ "Please pay 37,400 within 14 days." ] ],
	[ "saledraft", "sale", "Sale agreement", "draft", "Contracts", "Sale agreement.docx", "mei", [ "Sale of the Wollongong depot.", "Employees move to the buyer." ] ],
	[ "assets", "bennett", "Asset list", "other", "Estate", "Asset list.csv", "sofia", [ "asset,value", "House,920000", "Savings,84250", "Shares,46300", "Car,14500" ] ],
	[ "willscan", "bennett", "Will of Walter Bennettsmith", "executed", "Wills", "Will of Walter Bennettsmith.pdf", "sofia", [ "Sample scan of a signed will." ] ],
	[ "search", "iannelli", "Will search letters", "correspondence", "Letters", "Will search letters.pdf", "sofia", [ "Do you hold a will for the late Rosa Iannellio?" ] ],
	[ "notes", "fiona", "Will instructions", "other", "Notes", "Will instructions.txt", "sofia", [ "Everything to her two nieces in equal shares.", "Sister to be executor." ] ],
	[ "ibwill", "ibrahim", "Signed will", "executed", "Wills", "Signed will.pdf", "daniel", [ "Sample scan of a signed will." ] ],
	[ "settled", "chandra", "Settlement statement", "executed", "Settlement", "Settlement statement.pdf", "mei", [ "Balance paid at settlement." ] ],
	[ "deed", "loan", "Loan deed", "executed", "Contracts", "Loan deed.pdf", "mei", [ "Loan of 40,000, repaid monthly." ] ],
	[ "costs", "rossi", "Signed costs agreement", "executed", "Costs", "Signed costs agreement.pdf", "daniel", [ "Sample costs agreement, signed." ] ],
	[ "receipt", "rossi", "Expert's invoice", "received", "Costs", "Expert invoice.pdf", "sofia", [ "Building report: 2,200.00 plus GST." ] ]
] ) {
	upload( "document." & row[ 1 ], row[ 7 ], "documents", { "matterId" : idOf( "matter." & row[ 2 ] ), "title" : row[ 3 ], "kind" : row[ 4 ], "category" : row[ 5 ], "note" : "First copy" }, row[ 6 ], row[ 8 ] );
}

/** Another version of a document already here. */
function newVersion( required string key, required string who, required string document, required string name, required string why, required array lines ){
	if ( !has( arguments.key ) ) {
		upload( arguments.key, arguments.who, "documents/#idOf( 'document.' & arguments.document )#/upload", { "note" : arguments.why }, arguments.name, arguments.lines );
	}
}
newVersion( "version.offer2", "daniel", "offer", "Settlement offer v2.docx", "Adds the car", [ "Our client offers to divide the sale price of the house equally.", "Each keeps their own car." ] );
newVersion( "version.sale2", "mei", "saledraft", "Sale agreement v2.docx", "After the buyer's comments", [ "Sale of the Wollongong depot.", "Employees move to the buyer with their leave." ] );
newVersion( "version.statement2", "sofia", "statement", "Statement v2.docx", "Adds dates", [ "I run the cafe at 102 Sample Street.", "I first saw water on the floor on a Monday in June." ] );

// Approved by someone who did not make it.
for ( row in [ [ "offer", "principal" ], [ "demand", "daniel" ], [ "expert", "daniel" ] ] ) {
	if ( !has( "approved." & row[ 1 ] ) ) {
		versions = api( row[ 2 ], "GET", "documents/" & idOf( "document." & row[ 1 ] ) ).versions;
		versions.sort( ( a, b ) => b.versionNumber - a.versionNumber );
		api( row[ 2 ], "POST", "documents/#idOf( 'document.' & row[ 1 ] )#/approve", { "versionId" : versions[ 1 ].id, "sha256" : versions[ 1 ].sha256, "note" : "Read and approved." }, "approved." & row[ 1 ] );
		note( "approved." & row[ 1 ], versions[ 1 ].id );
	}
}

if ( !has( "evidence.rossi" ) ) {
	acceptance = api( "principal", "GET", "engagements/" & idOf( "engagement.rossi" ) ).acceptances[ 1 ].id;
	make( "evidence.rossi", "principal", "engagement-documents", { "acceptanceId" : acceptance, "documentId" : idOf( "document.costs" ) } );
}

// Letters made from the templates.
for ( row in [
	[ "nguyen", "letter", "Update before settlement", { "message" : "Settlement is booked. Please send us your insurance certificate." } ],
	[ "lease", "letter", "Update on the lease", { "message" : "The landlord has agreed to drop the demolition clause." } ],
	[ "rossi", "costs", "Costs letter", {} ]
] ) {
	if ( !has( "generated." & row[ 1 ] ) ) {
		made = api( "daniel", "POST", "document-templates/#idOf( 'template.' & row[ 2 ] )#/generate", { "matterId" : idOf( "matter." & row[ 1 ] ), "title" : row[ 3 ], "category" : "Letters", "inputs" : row[ 4 ] }, "generated." & row[ 1 ] );
		note( "generated." & row[ 1 ], structKeyExists( made, "id" ) ? made.id : 0 );
	}
}
</cfscript>
