/**
 * The reports as Excel workbooks. Each opens on a summary, with what makes it
 * up on a second sheet. Amounts, hours and dates are written as Excel's own
 * numbers and dates, so they can be added up and sorted; names are always
 * text, so one that starts with "=" is never run as a formula.
 */
component singleton {

	property name="writer" inject="XlsxWriter@core";

	variables.BY_LABELS = { "lawyer" : "Responsible lawyer", "type" : "Matter type", "area" : "Practice area", "stage" : "Stage" };
	variables.NONE_LABELS = { "lawyer" : "No responsible lawyer", "type" : "No matter type", "area" : "No practice area", "stage" : "No stage" };
	variables.STATUS_LABELS = { "open" : "Open", "on_hold" : "On hold", "closed" : "Closed" };

	variables.AGE_FIELDS = [ "notDue", "days1to30", "days31to60", "days61to90", "over90", "total" ];
	variables.AGE_HEADINGS = [ "Not yet due", "1 to 30 days", "31 to 60 days", "61 to 90 days", "Over 90 days", "Total owing" ];

	variables.TIME_COLUMNS = [
		{ field : "minutes",           label : "Hours",              hours : true },
		{ field : "workedMinutes",     label : "Before rounding up", hours : true },
		{ field : "hourlyMinutes",     label : "Charged by the hour", hours : true },
		{ field : "fixedFeeMinutes",   label : "Fixed fee",          hours : true },
		{ field : "noChargeMinutes",   label : "Not charged",        hours : true },
		{ field : "writtenOffMinutes", label : "Written off",        hours : true },
		{ field : "amount",            label : "Value ex GST",       hours : false },
		{ field : "billedAmount",      label : "Billed",             hours : false },
		{ field : "reservedAmount",    label : "On a draft",         hours : false },
		{ field : "unbilledAmount",    label : "Not yet billed",     hours : false },
		{ field : "writtenOffAmount",  label : "Value written off",  hours : false }
	];

	binary function unpaidBills( required struct report ){
		var summary = opening( "Unpaid bills by age", "As at #shown( arguments.report.today )#. Days are counted from the due date. Amounts include GST." );
		var detail  = [ headings( [ "Client", "Invoice", "Matter number", "Matter", "Issued", "Due" ], [ "Days overdue", "Invoice total", "Owing" ] ) ];

		summary.append( headings( [ "Client" ], variables.AGE_HEADINGS ) );

		for ( var debtor in arguments.report.clients ) {
			summary.append( debtRow( debtor.clientName, debtor.totals, "text", "amount" ) );

			for ( var invoice in debtor.invoices ) {
				detail.append( [
					textCell( debtor.clientName ),
					textCell( invoice.invoiceNumber ),
					textCell( invoice.matterNumber ),
					textCell( invoice.matterTitle ),
					dateCell( invoice.issuedOn ),
					dateCell( invoice.dueOn ),
					numberCell( invoice.daysOverdue, "whole" ),
					numberCell( invoice.total, "amount" ),
					numberCell( invoice.outstanding, "amount" )
				] );
			}
		}

		summary.append( debtRow( "Total", arguments.report.totals, "bold", "boldAmount" ) );

		return variables.writer.write( [
			sheet( "By client", [ 36, 14, 14, 14, 14, 14, 16 ], summary, summaryTop() ),
			sheet( "Invoices", [ 36, 16, 16, 40, 13, 13, 14, 15, 15 ], detail, 1 )
		] );
	}

	binary function timePerPerson( required struct report ){
		var labels  = variables.TIME_COLUMNS.map( ( column ) => column.label );
		var summary = opening( "Time per person", "Work done #shown( arguments.report.from )# to #shown( arguments.report.to )#." );
		var detail  = [ headings( [ "Person", "Matter number", "Matter" ], labels ) ];

		summary.append( headings( [ "Person" ], labels ) );

		for ( var person in arguments.report.people ) {
			summary.append( timeRow( [ textCell( person.staffName ) ], person, false ) );

			for ( var matter in person.matters ) {
				detail.append( timeRow( [ textCell( person.staffName ), textCell( matter.matterNumber ), textCell( matter.matterTitle ) ], matter, false ) );
			}
		}

		summary.append( timeRow( [ { "text" : "Total", "style" : "bold" } ], arguments.report.totals, true ) );

		var widths = variables.TIME_COLUMNS.map( ( column ) => 18 );

		return variables.writer.write( [
			sheet( "By person", joined( [ 30 ], widths ), summary, summaryTop() ),
			sheet( "By person and matter", joined( [ 30, 16, 40 ], widths ), detail, 1 )
		] );
	}

	/** @everyMatter summaries, as MatterService.list gives them */
	binary function mattersByStatus( required struct report, required array everyMatter ){
		var by      = arguments.report.by;
		var summary = opening( "Matters by status", "As at #shown( arguments.report.today )#." );
		var detail  = [ headings( [ "Matter number", "Matter", "Clients", "Status", "Responsible lawyer", "Practice area", "Matter type", "Stage", "Opened", "Closed" ], [] ) ];

		summary.append( headings( [ variables.BY_LABELS[ by ] ], [ "Open", "On hold", "Closed", "Total" ] ) );

		for ( var row in arguments.report.groups ) {
			summary.append( countRow( len( row.name ) ? row.name : variables.NONE_LABELS[ by ], row, "text", "whole" ) );
		}

		summary.append( countRow( "Total", arguments.report.totals, "bold", "boldWhole" ) );

		for ( var matter in arguments.everyMatter ) {
			detail.append( [
				textCell( matter.matterNumber ),
				textCell( matter.title ),
				textCell( matter.clientNames ),
				textCell( variables.STATUS_LABELS[ matter.status ] ),
				textCell( matter.responsibleName ),
				textCell( matter.areaName ),
				textCell( matter.typeName ),
				textCell( matter.stageName ),
				dateCell( matter.openedOn ),
				dateCell( matter.closedOn )
			] );
		}

		return variables.writer.write( [
			sheet( "By status", [ 36, 12, 12, 12, 12 ], summary, summaryTop() ),
			sheet( "Matters", [ 16, 40, 36, 12, 26, 24, 28, 22, 13, 13 ], detail, 1 )
		] );
	}

	/* ----------------------------------------------------------- internals */

	/** A summary's title, what it covers, and a blank row. Its headings come next: see summaryTop(). */
	private array function opening( required string title, required string covers ){
		return [
			[ { "text" : arguments.title, "style" : "title" } ],
			[ { "text" : arguments.covers & " Only matters you may see.", "style" : "normal" } ],
			[]
		];
	}

	private numeric function summaryTop(){
		return 4;
	}

	private struct function sheet( required string name, required array widths, required array rows, required numeric frozenRows ){
		return {
			"name"        : arguments.name,
			"frozenRows"  : arguments.frozenRows,
			"columns"     : arguments.widths.map( ( width ) => { return { "width" : width, "style" : "normal" }; } ),
			"rows"        : arguments.rows,
			"validations" : []
		};
	}

	/** @right Headings above numbers, which Excel sets to the right. */
	private array function headings( required array left, required array right ){
		return joined(
			arguments.left.map( ( label ) => { return { "text" : label, "style" : "heading" }; } ),
			arguments.right.map( ( label ) => { return { "text" : label, "style" : "headingRight" }; } )
		);
	}

	private array function debtRow( required string label, required struct totals, required string textStyle, required string numberStyle ){
		var cells = [ { "text" : arguments.label, "style" : arguments.textStyle } ];

		for ( var field in variables.AGE_FIELDS ) {
			cells.append( numberCell( arguments.totals[ field ], arguments.numberStyle ) );
		}

		return cells;
	}

	private array function countRow( required string label, required struct counts, required string textStyle, required string numberStyle ){
		var cells = [ { "text" : arguments.label, "style" : arguments.textStyle } ];

		for ( var field in [ "open", "onHold", "closed", "total" ] ) {
			cells.append( numberCell( arguments.counts[ field ], arguments.numberStyle ) );
		}

		return cells;
	}

	private array function timeRow( required array lead, required struct totals, required boolean isTotal ){
		var cells = arguments.lead;

		for ( var column in variables.TIME_COLUMNS ) {
			var value = arguments.totals[ column.field ];

			cells.append( numberCell(
				column.hours ? numberFormat( value / 60, "0.0000" ) : value,
				arguments.isTotal ? "boldAmount" : "amount"
			) );
		}

		return cells;
	}

	private struct function textCell( required string value ){
		return { "text" : arguments.value, "style" : "text" };
	}

	private struct function numberCell( required any value, required string style ){
		return { "number" : arguments.value, "style" : arguments.style };
	}

	private struct function dateCell( required string value ){
		return { "date" : arguments.value, "style" : "date" };
	}

	/** 2026-12-22 -> 22/12/2026 */
	private string function shown( required string isoDay ){
		return right( arguments.isoDay, 2 ) & "/" & mid( arguments.isoDay, 6, 2 ) & "/" & left( arguments.isoDay, 4 );
	}

	private array function joined( required array first, required array second ){
		var all = arguments.first;

		for ( var item in arguments.second ) {
			all.append( item );
		}

		return all;
	}

}
