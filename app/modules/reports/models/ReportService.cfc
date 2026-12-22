/**
 * The reports: records other modules own, added up. Every number comes from
 * the service that lists the same records on screen, for the same user, so a
 * report agrees with its list and leaves out what a wall hides.
 */
component singleton {

	property name="invoices" inject="InvoiceService@billing";
	property name="time"     inject="TimeService@billing";
	property name="matters"  inject="MatterService@matters";
	property name="money"    inject="Money@billing";
	property name="clock"    inject="Clock@billing";
	property name="reader"   inject="ValueReader@clients";

	variables.ERROR = "Reports.InvalidFilter";

	variables.AGE_BANDS = [ "notDue", "days1to30", "days31to60", "days61to90", "over90" ];

	variables.MINUTE_FIELDS = [ "entries", "workedMinutes", "minutes", "hourlyMinutes", "fixedFeeMinutes", "noChargeMinutes", "writtenOffMinutes" ];
	variables.AMOUNT_FIELDS = [ "amount", "unbilledAmount", "reservedAmount", "billedAmount", "writtenOffAmount" ];

	variables.MATTER_GROUPS = [ "lawyer", "type", "area", "stage" ];

	/**
	 * Issued invoices still owing, by client, the client owing most first and
	 * each client's oldest first. Age is days past the due date, so a bill due
	 * today is not overdue.
	 */
	struct function unpaidBills( required numeric firmId, required struct user ){
		var today   = variables.clock.today();
		var unpaid  = variables.invoices.list( arguments.firmId, arguments.user, { "unpaid" : true }, 0 );
		var totals  = noDebt();
		var clients = {};

		for ( var invoice in unpaid ) {
			var overdue = len( invoice.dueOn ) ? max( 0, dateDiff( "d", parseDateTime( invoice.dueOn ), parseDateTime( today ) ) ) : 0;
			var band    = bandOf( overdue );
			// An invoice keeps the name it was billed to when the client is no longer linked.
			var key     = len( invoice.billToClientId ) ? "id:" & invoice.billToClientId : "name:" & invoice.billToName;

			if ( !structKeyExists( clients, key ) ) {
				clients[ key ] = {
					"clientId"   : invoice.billToClientId,
					"clientName" : invoice.billToName,
					"totals"     : noDebt(),
					"invoices"   : []
				};
			}

			addDebt( clients[ key ].totals, band, invoice.outstanding );
			addDebt( totals, band, invoice.outstanding );
			clients[ key ].invoices.append( {
				"id"            : invoice.id,
				"invoiceNumber" : invoice.invoiceNumber,
				"matterId"      : invoice.matterId,
				"matterNumber"  : invoice.matterNumber,
				"matterTitle"   : invoice.matterTitle,
				"issuedOn"      : invoice.issuedOn,
				"dueOn"         : invoice.dueOn,
				"daysOverdue"   : javacast( "int", overdue ),
				"band"          : band,
				"total"         : invoice.total,
				"outstanding"   : invoice.outstanding
			} );
		}

		var listed = [];

		for ( var key in clients ) {
			var one = clients[ key ];

			one.invoices.sort( ( a, b ) => {
				var byAge = compare( a.dueOn, b.dueOn );

				return byAge != 0 ? byAge : a.id - b.id;
			} );
			listed.append( one );
		}

		listed.sort( ( a, b ) => {
			var byDebt = money.compareAmounts( b.totals.total, a.totals.total );

			return byDebt != 0 ? byDebt : compareNoCase( a.clientName, b.clientName );
		} );

		return {
			"today"        : today,
			"invoiceCount" : javacast( "int", unpaid.len() ),
			"totals"       : totals,
			"clients"      : listed
		};
	}

	/**
	 * Time by person, and for each person by matter, for work done in a
	 * period. Someone with no time in it is not listed.
	 *
	 * @input from, to: yyyy-mm-dd. Without them, this month up to today.
	 */
	struct function timePerPerson( required numeric firmId, required struct user, required struct input ){
		var today  = variables.clock.today();
		var from   = reader.readDate( reader.valueOf( arguments.input, "from" ), "from", variables.ERROR );
		var to     = reader.readDate( reader.valueOf( arguments.input, "to" ), "to", variables.ERROR );

		to   = len( to ) ? to : today;
		from = len( from ) ? from : left( to, 8 ) & "01";

		if ( compare( from, to ) > 0 ) {
			throw( type = variables.ERROR, message = "The first day must be on or before the last.", extendedInfo = "from" );
		}

		var totals = noTime();
		var people = [];
		var person = {};

		// In order of person, so each one's matters come together.
		for ( var row in variables.time.totalsByPersonAndMatter( arguments.firmId, arguments.user, { "from" : from, "to" : to } ) ) {
			if ( person.isEmpty() || person.staffId != row.staffId ) {
				person = noTime();
				person[ "staffId" ]   = row.staffId;
				person[ "staffName" ] = row.staffName;
				person[ "matters" ]   = [];
				people.append( person );
			}

			addTime( person, row );
			addTime( totals, row );
			row.delete( "staffId" );
			row.delete( "staffName" );
			person.matters.append( row );
		}

		return { "today" : today, "from" : from, "to" : to, "totals" : totals, "people" : people };
	}

	/** @input by: lawyer (when not given), type, area or stage */
	struct function mattersByStatus( required numeric firmId, required struct user, required struct input ){
		var given  = reader.valueOf( arguments.input, "by" );
		var by     = isSimpleValue( given ) && !len( given ) ? "lawyer" : reader.readChoice( given, variables.MATTER_GROUPS, "by", variables.ERROR );
		var groups = variables.matters.countByStatus( arguments.firmId, arguments.user, by );
		var totals = { "open" : 0, "onHold" : 0, "closed" : 0, "total" : 0 };

		for ( var row in groups ) {
			for ( var field in totals ) {
				totals[ field ] = javacast( "int", totals[ field ] + row[ field ] );
			}
		}

		return { "today" : variables.clock.today(), "by" : by, "totals" : totals, "groups" : groups };
	}

	/** Every matter the user may see, for the file. */
	array function everyMatter( required numeric firmId, required struct user ){
		return variables.matters.list( arguments.firmId, arguments.user, {}, variables.matters.count( arguments.firmId, arguments.user ) );
	}

	/* ----------------------------------------------------------- internals */

	private string function bandOf( required numeric daysOverdue ){
		if ( arguments.daysOverdue <= 0 ) {
			return "notDue";
		}

		if ( arguments.daysOverdue <= 30 ) {
			return "days1to30";
		}

		if ( arguments.daysOverdue <= 60 ) {
			return "days31to60";
		}

		return arguments.daysOverdue <= 90 ? "days61to90" : "over90";
	}

	private struct function noDebt(){
		var empty = { "total" : "0.00" };

		for ( var band in variables.AGE_BANDS ) {
			empty[ band ] = "0.00";
		}

		return empty;
	}

	private function addDebt( required struct totals, required string band, required string owing ){
		arguments.totals[ arguments.band ] = variables.money.add( arguments.totals[ arguments.band ], arguments.owing );
		arguments.totals[ "total" ]        = variables.money.add( arguments.totals.total, arguments.owing );
	}

	private struct function noTime(){
		var empty = {};

		for ( var field in variables.MINUTE_FIELDS ) {
			empty[ field ] = javacast( "int", 0 );
		}

		for ( var amount in variables.AMOUNT_FIELDS ) {
			empty[ amount ] = "0.00";
		}

		return empty;
	}

	private function addTime( required struct totals, required struct row ){
		for ( var field in variables.MINUTE_FIELDS ) {
			arguments.totals[ field ] = javacast( "int", arguments.totals[ field ] + arguments.row[ field ] );
		}

		for ( var amount in variables.AMOUNT_FIELDS ) {
			arguments.totals[ amount ] = variables.money.add( arguments.totals[ amount ], arguments.row[ amount ] );
		}
	}

}
