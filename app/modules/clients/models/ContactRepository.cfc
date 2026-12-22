/**
 * The `contacts` rows themselves: kind, names for display and sorting,
 * status and notes. Details live in ContactDetailRepository and the
 * one-to-many lists in their own repositories.
 */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "contacts";
	variables.ORDER_BY = [ "sort_name" ];
	variables.FIELDS   = [
		{ column : "kind",         key : "kind",        type : "string" },
		{ column : "display_name", key : "displayName", type : "string" },
		{ column : "sort_name",    key : "sortName",    type : "string" },
		{ column : "status",       key : "status",      type : "string" },
		{ column : "notes",        key : "notes",       type : "string" }
	];

	/** Whether a matter on a legal hold names them, as its client, a person, a party in court or someone served. */
	boolean function isOnHeldMatter( required numeric firmId, required numeric id ){
		return queryExecute(
			"SELECT h.id
			   FROM legal_holds h
			  WHERE h.firm_id = :firmId AND h.released_at IS NULL
			    AND ( EXISTS ( SELECT 1 FROM matter_participants mp
			                    WHERE mp.matter_id = h.matter_id AND mp.contact_id = :id )
			       OR EXISTS ( SELECT 1 FROM matter_clients mc
			                     JOIN clients cl ON cl.id = mc.client_id
			                    WHERE mc.matter_id = h.matter_id AND cl.contact_id = :id )
			       OR EXISTS ( SELECT 1 FROM matter_proceedings l
			                     JOIN proceeding_participants pp ON pp.proceeding_id = l.proceeding_id
			                    WHERE l.matter_id = h.matter_id AND ( pp.contact_id = :id OR pp.represented_by_id = :id ) )
			       OR EXISTS ( SELECT 1 FROM matter_proceedings l
			                     JOIN document_services s ON s.proceeding_id = l.proceeding_id
			                    WHERE l.matter_id = h.matter_id AND s.served_on_id = :id ) )
			  LIMIT 1",
			{
				firmId : { value : arguments.firmId, cfsqltype : "bigint" },
				id     : { value : arguments.id, cfsqltype : "bigint" }
			}
		).recordCount > 0;
	}

	/**
	 * A page of contacts matching the filters, by sort name.
	 *
	 * @filters q (name, former name, alias, email or phone), kind, status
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
				"c.id",
				"c.version",
				"c.created_at",
				"c.updated_at",
				"c.kind",
				"c.display_name",
				"c.sort_name",
				"c.status",
				"c.notes"
			] )
			.orderBy( "c.sort_name" )
			.orderBy( "c.id" )
			.limit( arguments.limit )
			.offset( arguments.offset )
			.get() ) {
			records.append( toRecord( row ) );
		}

		return records;
	}

	numeric function countSearch( required numeric firmId, required struct filters ){
		return searchQuery( arguments.firmId, arguments.filters ).count();
	}

	/* ----------------------------------------------------------- internals */

	private function searchQuery( required numeric firmId, required struct filters ){
		var q = variables.query.from( "contacts AS c" ).where( "c.firm_id", arguments.firmId );

		if ( len( arguments.filters.kind ?: "" ) ) {
			q.where( "c.kind", arguments.filters.kind );
		}

		if ( len( arguments.filters.status ?: "" ) ) {
			q.where( "c.status", arguments.filters.status );
		}

		var text = trim( arguments.filters.q ?: "" );

		if ( len( text ) ) {
			var like     = "%" & escapeLike( text ) & "%";
			var sql      = "
				( c.display_name LIKE ?
				  OR EXISTS ( SELECT 1 FROM contact_names n
				              WHERE n.contact_id = c.id AND n.firm_id = c.firm_id AND n.name LIKE ? )
				  OR EXISTS ( SELECT 1 FROM contact_emails e
				              WHERE e.contact_id = c.id AND e.firm_id = c.firm_id AND e.email LIKE ? )";
			var bindings = [ like, like, like ];
			var digits   = reReplace( text, "[^0-9]", "", "all" );

			// A phone number is matched on its digits, however it was typed.
			if ( len( digits ) >= 4 ) {
				sql &= "
				  OR EXISTS ( SELECT 1 FROM contact_phones p
				              WHERE p.contact_id = c.id AND p.firm_id = c.firm_id
				                AND REPLACE( REPLACE( REPLACE( REPLACE( p.number, ' ', '' ), '-', '' ), '(', '' ), ')', '' ) LIKE ? )";
				bindings.append( "%" & digits & "%" );
			}

			q.whereRaw( sql & " )", bindings );
		}

		return q;
	}

	/** `%` and `_` typed by a person are text, not wildcards. */
	private string function escapeLike( required string text ){
		return replace( replace( replace( arguments.text, "\", "\\", "all" ), "%", "\%", "all" ), "_", "\_", "all" );
	}

}
