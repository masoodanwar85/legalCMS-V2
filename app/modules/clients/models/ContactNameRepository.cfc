/**
 * Former names and aliases. `previous` rows are written when a contact's name
 * changes; `alias` rows are the "also known as" list staff keep. A conflict
 * search reads both.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	/**
	 * contact id (as a string) -> { previous : [ names ], aliases : [ names ] }
	 */
	struct function namesFor( required numeric firmId, required array contactIds ){
		var found = {};

		if ( arguments.contactIds.isEmpty() ) {
			return found;
		}

		for ( var row in variables.query
			.from( "contact_names" )
			.select( [ "contact_id", "kind", "name" ] )
			.where( "firm_id", arguments.firmId )
			.whereIn( "contact_id", arguments.contactIds )
			.orderBy( "id" )
			.get() ) {
			var key = toString( row.contact_id );

			if ( !structKeyExists( found, key ) ) {
				found[ key ] = { "previous" : [], "aliases" : [] };
			}

			var group = found[ key ];
			var names = row.kind == "alias" ? group.aliases : group.previous;

			names.append( row.name );

			if ( row.kind == "alias" ) {
				group[ "aliases" ] = names;
			} else {
				group[ "previous" ] = names;
			}

			found[ key ] = group;
		}

		return found;
	}

	/** Record a name the contact no longer goes by, once. */
	function addPrevious( required numeric firmId, required numeric contactId, required string name ){
		var already = variables.query
			.from( "contact_names" )
			.where( "firm_id", arguments.firmId )
			.where( "contact_id", arguments.contactId )
			.where( "kind", "previous" )
			.where( "name", arguments.name )
			.count();

		if ( already == 0 ) {
			insertName( arguments.firmId, arguments.contactId, "previous", arguments.name );
		}

		return this;
	}

	/** Set the contact's aliases to exactly these names. Former names stay. */
	function replaceAliases( required numeric firmId, required numeric contactId, required array names ){
		variables.query
			.from( "contact_names" )
			.where( "firm_id", arguments.firmId )
			.where( "contact_id", arguments.contactId )
			.where( "kind", "alias" )
			.delete();

		for ( var alias in arguments.names ) {
			insertName( arguments.firmId, arguments.contactId, "alias", alias );
		}

		return this;
	}

	private function insertName(
		required numeric firmId,
		required numeric contactId,
		required string kind,
		required string name
	){
		variables.query
			.from( "contact_names" )
			.insert( {
				"firm_id"    : arguments.firmId,
				"contact_id" : arguments.contactId,
				"kind"       : arguments.kind,
				"name"       : arguments.name,
				"created_at" : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );
	}

}
