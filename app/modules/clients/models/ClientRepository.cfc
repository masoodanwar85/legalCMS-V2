/**
 * Clients: the contacts the firm acts for. See FirmRecordRepository.
 *
 * There is no delete. A former client stays, so a conflict check years later
 * still finds them.
 */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "clients";
	variables.ORDER_BY = [ "client_number" ];
	variables.FIELDS   = [
		{ column : "contact_id",    key : "contactId",    type : "id" },
		{ column : "client_number", key : "clientNumber", type : "string" },
		{ column : "status",        key : "status",       type : "string" },
		{ column : "opened_on",     key : "openedOn",     type : "date" },
		{ column : "closed_on",     key : "closedOn",     type : "date" },
		{ column : "notes",         key : "notes",        type : "string" }
	];

	/**
	 * The client record of each of these contacts that has one:
	 * contact id (as a string) -> { id, clientNumber, status }.
	 */
	struct function forContacts( required numeric firmId, required array contactIds ){
		var found = {};

		if ( arguments.contactIds.isEmpty() ) {
			return found;
		}

		for ( var row in variables.query
			.from( "clients" )
			.select( [ "id", "contact_id", "client_number", "status" ] )
			.where( "firm_id", arguments.firmId )
			.whereIn( "contact_id", arguments.contactIds )
			.get() ) {
			found[ toString( row.contact_id ) ] = {
				"id"           : javacast( "long", row.id ),
				"clientNumber" : row.client_number,
				"status"       : row.status
			};
		}

		return found;
	}

	/**
	 * A page of clients with their contact's name.
	 *
	 * @filters q (client number or name), status
	 */
	array function search(
		required numeric firmId,
		required struct filters,
		numeric limit  = 25,
		numeric offset = 0
	){
		var records = [];

		for ( var row in searchQuery( arguments.firmId, arguments.filters )
			.select( [
				"cl.id",
				"cl.version",
				"cl.created_at",
				"cl.updated_at",
				"cl.contact_id",
				"cl.client_number",
				"cl.status",
				"cl.opened_on",
				"cl.closed_on",
				"cl.notes",
				"c.display_name",
				"c.kind"
			] )
			.orderBy( "c.sort_name" )
			.orderBy( "cl.id" )
			.limit( arguments.limit )
			.offset( arguments.offset )
			.get() ) {
			var record = toRecord( row );

			record[ "contactName" ] = row.display_name;
			record[ "contactKind" ] = row.kind;
			records.append( record );
		}

		return records;
	}

	numeric function countSearch( required numeric firmId, required struct filters ){
		return searchQuery( arguments.firmId, arguments.filters ).count();
	}

	private function searchQuery( required numeric firmId, required struct filters ){
		var q = variables.query
			.from( "clients AS cl" )
			.join( "contacts AS c", "c.id", "cl.contact_id" )
			.where( "cl.firm_id", arguments.firmId );

		if ( len( arguments.filters.status ?: "" ) ) {
			q.where( "cl.status", arguments.filters.status );
		}

		var text = trim( arguments.filters.q ?: "" );

		if ( len( text ) ) {
			var like = "%" & replace( replace( replace( text, "\", "\\", "all" ), "%", "\%", "all" ), "_", "\_", "all" ) & "%";

			// A number that went when its client was merged still finds them.
			q.whereRaw(
				"( cl.client_number LIKE ? OR c.display_name LIKE ?
				   OR EXISTS ( SELECT 1 FROM contact_merges cm
				               WHERE cm.kept_contact_id = c.id AND cm.firm_id = c.firm_id AND cm.gone_client_number LIKE ? ) )",
				[ like, like, like ]
			);
		}

		return q;
	}

}
