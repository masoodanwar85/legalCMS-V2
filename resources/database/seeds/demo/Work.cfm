<cfscript>
// Tasks and running workflows. Included by DemoData.cfm.

make( "run.nguyen", "mei", "workflow-instances", { "matterId" : idOf( "matter.nguyen" ), "templateId" : idOf( "flow.purchase" ), "startOn" : wd( -20 ) } );
make( "run.debt", "daniel", "workflow-instances", { "matterId" : idOf( "matter.debt" ), "templateId" : idOf( "flow.intake" ), "startOn" : wd( -3 ) } );

// key, matter, title, due in days, priority, assignee, needs approval, state
for ( row in [
	[ "nguyen.keys", "nguyen", "Tell the client how to collect the keys", 11, "normal", "sofia", false, "" ],
	[ "nguyen.final", "nguyen", "Arrange the final inspection", 8, "high", "mei", false, "" ],
	[ "nguyen.stamp", "nguyen", "Lodge the duty form", -2, "high", "mei", false, "" ],
	[ "nguyen.search", "nguyen", "Order the title search", -50, "normal", "sofia", false, "done" ],
	[ "harper.disclose", "harper", "Chase the other side's bank statements", 1, "high", "daniel", false, "" ],
	[ "harper.offer", "harper", "Draft the settlement offer", 6, "normal", "daniel", true, "submitted" ],
	[ "harper.values", "harper", "Get the house valued", -30, "normal", "daniel", false, "done" ],
	[ "parenting.plan", "parenting", "Draft a parenting plan", 9, "normal", "daniel", false, "" ],
	[ "rossi.brief", "rossi", "Brief counsel for the hearing", 3, "high", "daniel", true, "" ],
	[ "rossi.photos", "rossi", "Put the photos in date order", 0, "normal", "sofia", false, "" ],
	[ "rossi.witness", "rossi", "Finish Marco's statement", -4, "high", "daniel", true, "rejected" ],
	[ "rossi.expert", "rossi", "Send the expert's report to the other side", -12, "high", "sofia", true, "approved" ],
	[ "kaur.position", "kaur", "Write the position paper", 2, "high", "owner", false, "" ],
	[ "kaur.loss", "kaur", "Work out lost wages", 4, "normal", "sofia", false, "" ],
	[ "kaur.contract", "kaur", "Get a copy of the employment contract", -40, "normal", "sofia", false, "done" ],
	[ "kaur.reference", "kaur", "Draft an agreed reference", 7, "low", "owner", false, "" ],
	[ "lease.markup", "lease", "Mark up the landlord's draft", 0, "high", "mei", false, "" ],
	[ "lease.rent", "lease", "Compare the rent review clauses", -1, "normal", "mei", false, "" ],
	[ "lease.call", "lease", "Call the landlord's agent", -9, "normal", "mei", false, "done" ],
	[ "supply.prices", "supply", "Ask for the price list again", 20, "low", "mei", false, "" ],
	[ "debt.demand", "debt", "Send the letter of demand", -70, "high", "owner", false, "done" ],
	[ "debt.invoices", "debt", "Match invoices to site diaries", 5, "normal", "sofia", false, "" ],
	[ "debt.costs", "debt", "Give the client an updated costs estimate", 0, "normal", "owner", false, "" ],
	[ "sale.staff", "sale", "List staff entitlements", 5, "normal", "mei", false, "" ],
	[ "sale.draft3", "sale", "Third draft of the sale agreement", 2, "high", "principal", false, "" ],
	[ "sale.search", "sale", "Search the plant register", -25, "normal", "mei", false, "done" ],
	[ "sale.brochure", "sale", "Review the sale brochure", -15, "low", "mei", false, "cancelled" ],
	[ "bennett.tax", "bennett", "Ask the accountant about the last tax return", 6, "normal", "owner", false, "" ],
	[ "bennett.house", "bennett", "Prepare the transfer of the house", 14, "normal", "sofia", true, "" ],
	[ "bennett.shares", "bennett", "Sell the shares", -45, "normal", "sofia", false, "done" ],
	[ "iannelli.search", "iannelli", "Ask three more firms about a will", 1, "normal", "sofia", false, "" ],
	[ "iannelli.family", "iannelli", "Draw the family tree", -6, "normal", "daniel", false, "" ],
	[ "fiona.draft", "fiona", "Send the draft will to Fiona", 2, "normal", "sofia", true, "submitted" ],
	[ "fiona.attorney", "fiona", "Draft both powers of attorney", 6, "normal", "sofia", false, "" ],
	[ "ibrahim.codicil", "ibrahim", "Book a time to sign the codicil", 10, "normal", "daniel", false, "" ],
	[ "chandra.report", "chandra", "Report to the client after settlement", -27, "normal", "mei", false, "done" ],
	[ "loan.store", "loan", "Send the client a copy of the deed", -20, "normal", "mei", false, "done" ]
] ) {
	key  = "task." & row[ 1 ];
	body = { "matterId" : idOf( "matter." & row[ 2 ] ), "title" : row[ 3 ], "priority" : row[ 5 ], "dueOn" : row[ 4 ] == 0 ? TODAY : wd( row[ 4 ] ), "assigneeStaffId" : idOf( "staff." & row[ 6 ] ), "needsApproval" : row[ 7 ] };
	if ( row[ 5 ] == "high" && !len( row[ 8 ] ) ) {
		body[ "remindOn" ]    = wd( row[ 4 ] - 3 );
		body[ "escalateOn" ]  = wd( row[ 4 ] + 5 );
	}
	make( key, "principal", "tasks", body );
	if ( row[ 7 ] ) {
		make( key & ".approver", "principal", "task-assignments", { "taskId" : idOf( key ), "staffId" : idOf( row[ 6 ] == "daniel" ? "staff.principal" : "staff.daniel" ), "role" : "approver" } );
	}
	approver = row[ 6 ] == "daniel" ? "principal" : "daniel";
	if ( listFind( "done,submitted,rejected,approved", row[ 8 ] ) ) {
		act( key & ".done", row[ 6 ], "tasks", idOf( key ), "complete" );
	}
	if ( row[ 8 ] == "approved" ) {
		act( key & ".approved", approver, "tasks", idOf( key ), "approve" );
	} else if ( row[ 8 ] == "rejected" ) {
		act( key & ".rejected", approver, "tasks", idOf( key ), "reject", { "note" : "Add the dates of each leak, then send it back." } );
	} else if ( row[ 8 ] == "cancelled" ) {
		act( key & ".cancelled", "principal", "tasks", idOf( key ), "cancel" );
	}
}

make( "taskhelper.rossi", "principal", "task-assignments", { "taskId" : idOf( "task.rossi.brief" ), "staffId" : idOf( "staff.sofia" ), "role" : "assignee" } );
make( "taskwait.rossi", "daniel", "task-dependencies", { "taskId" : idOf( "task.rossi.brief" ), "dependsOnTaskId" : idOf( "task.rossi.witness" ) } );
make( "taskwait.nguyen", "mei", "task-dependencies", { "taskId" : idOf( "task.nguyen.keys" ), "dependsOnTaskId" : idOf( "task.nguyen.final" ) } );

for ( row in [
	[ "rossi.brief", [ "Statement", "Expert's report", "Photos", "Chronology" ] ], [ "nguyen.final", [ "Agree a time with the agent", "Send the client a checklist" ] ],
	[ "sale.staff", [ "Annual leave", "Long service leave", "Superannuation" ] ], [ "kaur.position", [ "Timeline", "What we ask for" ] ]
] ) {
	for ( n = 1; n <= row[ 2 ].len(); n++ ) {
		make( "item.#row[ 1 ]#.#n#", "principal", "task-checklists", { "taskId" : idOf( "task." & row[ 1 ] ), "label" : row[ 2 ][ n ] } );
	}
}
for ( done in [ "rossi.brief.1", "rossi.brief.2", "sale.staff.1", "kaur.position.1" ] ) {
	if ( !has( "tick." & done ) ) {
		itemId = queryExecute(
			"SELECT id, version FROM task_checklists WHERE firm_id = :firmId AND task_id = :taskId ORDER BY id LIMIT #listLast( done, '.' ) - 1#, 1",
			{ firmId : { value : seed.firmId, cfsqltype : "cf_sql_bigint" }, taskId : { value : idOf( "task." & listDeleteAt( done, 3, "." ) ), cfsqltype : "cf_sql_bigint" } }
		);
		api( "principal", "PATCH", "task-checklists/" & itemId.id, { "isDone" : true, "version" : itemId.version }, "tick." & done );
		note( "tick." & done, itemId.id );
	}
}
</cfscript>
