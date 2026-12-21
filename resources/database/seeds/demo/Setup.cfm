<cfscript>
// Practice areas, matter types, stages, fields, templates and clauses. Included by DemoData.cfm.

for ( row in [
	[ "property", "Property and Conveyancing", "PROP" ], [ "family", "Family Law", "FAM" ], [ "lit", "Civil Litigation", "LIT" ],
	[ "estates", "Wills and Estates", "EST" ], [ "commercial", "Commercial", "COM" ], [ "employment", "Employment", "EMP" ]
] ) {
	make( "area." & row[ 1 ], "owner", "practice-areas", { "name" : row[ 2 ], "code" : row[ 3 ], "description" : "Sample practice area" } );
}

for ( row in [
	[ "purchase", "property", "Residential purchase", [ "House", "Strata unit" ], [ "Contract review", "Exchanged", "Settlement booked", "Settled" ] ],
	[ "financial", "family", "Property settlement", [ "Married", "De facto" ], [ "Disclosure", "Negotiation", "Consent orders" ] ],
	[ "dispute", "lit", "Contract dispute", [ "Building work", "Debt recovery" ], [ "Letter of demand", "Pleadings", "Evidence", "Hearing" ] ],
	[ "will", "estates", "Will and powers of attorney", [ "Single", "Couple" ], [ "Instructions", "Drafting", "Signed" ] ],
	[ "probate", "estates", "Estate administration", [ "With a will", "Without a will" ], [ "Gathering assets", "Application lodged", "Administration", "Distribution" ] ],
	[ "agreement", "commercial", "Commercial agreement", [ "Lease", "Business sale" ], [ "Drafting", "Negotiation", "Signed" ] ],
	[ "dismissal", "employment", "Dismissal claim", [ "Employee", "Employer" ], [ "Advice", "Conciliation", "Hearing" ] ]
] ) {
	make( "type." & row[ 1 ], "owner", "matter-types", { "name" : row[ 3 ], "practiceAreaId" : idOf( "area." & row[ 2 ] ) } );
	for ( n = 1; n <= row[ 4 ].len(); n++ ) {
		make( "subtype.#row[ 1 ]#.#n#", "owner", "matter-subtypes", { "name" : row[ 4 ][ n ], "matterTypeId" : idOf( "type." & row[ 1 ] ) } );
	}
	for ( n = 1; n <= row[ 5 ].len(); n++ ) {
		make( "stage.#row[ 1 ]#.#n#", "owner", "matter-stages", { "name" : row[ 5 ][ n ], "matterTypeId" : idOf( "type." & row[ 1 ] ), "sortOrder" : n * 10 } );
	}
}

make( "group.bluegum", "owner", "matter-groups", { "name" : "Bluegum Bakery work", "description" : "Everything for the bakery and its owners." } );

make( "field.settle", "owner", "matter-custom-fields", { "fieldKey" : "settlement_date", "label" : "Settlement date", "fieldType" : "date", "matterTypeId" : idOf( "type.purchase" ) } );
make( "field.price", "owner", "matter-custom-fields", { "fieldKey" : "purchase_price", "label" : "Purchase price", "fieldType" : "number", "matterTypeId" : idOf( "type.purchase" ) } );
make( "field.finance", "owner", "matter-custom-fields", { "fieldKey" : "finance", "label" : "Finance", "fieldType" : "choice", "choices" : [ "Cash", "Loan approved", "Loan pending" ], "matterTypeId" : idOf( "type.purchase" ) } );
make( "field.referred", "owner", "matter-custom-fields", { "fieldKey" : "referred_by", "label" : "Referred by", "fieldType" : "text" } );

make( "retain.purchase", "owner", "retention-rules", { "matterTypeId" : idOf( "type.purchase" ), "years" : 7, "source" : "Sample period for the demo. Set your own from your own advice." } );
make( "retain.will", "owner", "retention-rules", { "matterTypeId" : idOf( "type.will" ), "permanent" : true, "source" : "Sample period for the demo. Set your own from your own advice." } );

/* ---------- clauses and document templates ---------- */

for ( row in [
	[ "privacy", "sample-privacy", "Privacy", "General", "We keep your information private and use it only to do your work." ],
	[ "costs", "sample-costs", "How we charge", "Costs", "We charge for our time in six-minute units, plus what we pay to others for you." ],
	[ "ending", "sample-ending", "Ending our work", "General", "You may end our work at any time by telling us in writing." ]
] ) {
	make( "clause." & row[ 1 ], "daniel", "clauses", { "clauseKey" : row[ 2 ], "name" : row[ 3 ], "category" : row[ 4 ], "body" : "#SAMPLE# #row[ 5 ]#", "changeNote" : "First version" } );
	approveText( "clause." & row[ 1 ], "clauses" );
}

NL = chr( 10 );
make( "template.letter", "daniel", "document-templates", {
	"name" : "Letter to client", "category" : "Correspondence", "description" : "A short update to the client.", "documentKind" : "correspondence",
	"changeNote" : "First version",
	"body" : [ "## {{firm.name}}", "", "{{today.long}}", "", "Dear {{client.name}}", "", "Our reference: {{matter.number}} {{matter.title}}", "", "{{input.message}}", "", "Yours faithfully", "{{user.name}}", "", SAMPLE ].toList( NL )
} );
make( "template.costs", "daniel", "document-templates", {
	"name" : "Costs letter", "category" : "Costs", "description" : "Sets out how we charge.", "documentKind" : "correspondence", "changeNote" : "First version",
	"body" : [ "## Costs letter", "", "To: {{client.name}}", "Matter: {{matter.number}} {{matter.title}}", "", "{{clause:sample-costs}}", "", "{{clause:sample-privacy}}", "", "{{clause:sample-ending}}", "", "Your lawyer is {{matter.responsible}}." ].toList( NL )
} );
make( "template.will", "daniel", "document-templates", {
	"name" : "Simple will", "category" : "Wills", "description" : "Filled in from a will record.", "documentKind" : "draft", "changeNote" : "First version",
	"body" : [
		"## Will of {{will.name}}", "", SAMPLE, "", "I appoint {{will.executorNames}} as my executor.", "",
		"{{##each will.gifts}}", "I give {{item.recipient}}: {{item.description}}", "{{/each}}", "",
		"What is left goes to:", "{{##each will.residue}}", "{{item.recipient}}: {{item.share}}", "{{/each}}"
	].toList( NL )
} );
for ( name in [ "letter", "costs", "will" ] ) {
	approveText( "template." & name, "document-templates" );
}
make( "template.draft", "daniel", "document-templates", {
	"name" : "File note", "category" : "File notes", "description" : "Still being written: not approved for use yet.", "documentKind" : "other", "changeNote" : "First version",
	"body" : [ "## File note", "", "{{matter.number}} {{matter.title}}", "{{today.long}}, {{user.name}}", "", "{{input.note}}" ].toList( NL )
} );
// A clause with a newer draft waiting for approval.
if ( !has( "clause.costs.draft2" ) ) {
	api( "daniel", "POST", "clauses/#idOf( 'clause.costs' )#/draft", { "body" : "#SAMPLE# We charge for our time in six-minute units and tell you before the estimate changes.", "changeNote" : "Mentions the estimate" }, "clause.costs.draft2" );
	note( "clause.costs.draft2", 0 );
}

/** The principal approves the draft someone else wrote. */
function approveText( required string key, required string resource ){
	if ( has( arguments.key & ".approved" ) ) {
		return;
	}
	var drafts = api( "principal", "GET", "#arguments.resource#/#idOf( arguments.key )#" ).versions.filter( ( v ) => v.status == "draft" );
	api( "principal", "POST", "#arguments.resource#/#idOf( arguments.key )#/approve", { "versionId" : drafts[ 1 ].id, "version" : drafts[ 1 ].version }, arguments.key & ".approved" );
	note( arguments.key & ".approved", drafts[ 1 ].id );
}

/* ---------- workflows ---------- */

make( "flow.purchase", "principal", "workflow-templates", { "name" : "Residential purchase steps", "description" : "Sample steps and day counts. Change them to suit.", "matterTypeId" : idOf( "type.purchase" ) } );
buildFlow( "flow.purchase", [
	[ "Before exchange", [ [ "Review the contract", 2, "lawyer", [ "Title search", "Special conditions" ] ], [ "Write to the client with advice", 5, "lawyer", [] ] ] ],
	[ "To settlement", [ [ "Order searches", 7, "paralegal", [ "Council", "Water" ] ], [ "Book settlement", 30, "paralegal", [] ] ] ]
] );
make( "flow.intake", "principal", "workflow-templates", { "name" : "New litigation file", "description" : "Sample first steps for a dispute.", "matterTypeId" : idOf( "type.dispute" ) } );
buildFlow( "flow.intake", [
	[ "First week", [ [ "Collect the documents", 3, "paralegal", [ "Contract", "Emails", "Photos" ] ], [ "Write a chronology", 7, "lawyer", [] ] ] ]
] );

/** Fill in and publish the draft a new workflow starts with. Each step waits for the one before. */
function buildFlow( required string key, required array stages ){
	if ( has( arguments.key & ".published" ) ) {
		return;
	}
	var versionId = api( "principal", "GET", "workflow-templates/#idOf( arguments.key )#" ).draftVersionId;
	var before    = "";
	for ( var s = 1; s <= arguments.stages.len(); s++ ) {
		var stageKey = "#arguments.key#.stage#s#";
		makeStep( stageKey, "workflow-stages", "stages", versionId, { "workflowVersionId" : versionId, "name" : arguments.stages[ s ][ 1 ], "sortOrder" : s * 10 } );
		for ( var t = 1; t <= arguments.stages[ s ][ 2 ].len(); t++ ) {
			var step    = arguments.stages[ s ][ 2 ][ t ];
			var stepKey = "#stageKey#.step#t#";
			makeStep( stepKey, "workflow-steps", "steps", versionId, {
				"workflowVersionId" : versionId, "stageId" : idOf( stageKey ), "title" : step[ 1 ], "dueOffsetDays" : step[ 2 ], "assignRole" : step[ 3 ],
				"checklist" : step[ 4 ], "sortOrder" : s * 10 + t
			} );
			if ( len( before ) ) {
				make( stepKey & ".waits", "principal", "workflow-dependencies", { "stepId" : idOf( stepKey ), "dependsOnStepId" : idOf( before ) } );
			}
			before = stepKey;
		}
	}
	act( arguments.key & ".published", "principal", "workflow-versions", versionId, "publish" );
}

/** These answer with the whole version, so the new part is its newest one. */
function makeStep( required string key, required string resource, required string list, required numeric versionId, required struct body ){
	if ( !has( arguments.key ) ) {
		api( "principal", "POST", arguments.resource, arguments.body, arguments.key );
		note( arguments.key, arrayMax( api( "principal", "GET", "workflow-versions/#arguments.versionId#" )[ arguments.list ].map( ( part ) => part.id ) ) );
	}
}
</cfscript>
