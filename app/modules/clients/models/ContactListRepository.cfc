/**
 * A contact's one-to-many list (addresses, emails, phones): read for a page of
 * contacts in one query, and written by replacing the whole list. A subclass
 * names its table and fields:
 *
 *     variables.TABLE  = "contact_emails";
 *     variables.FIELDS = [
 *         { column : "kind",  key : "kind" },
 *         { column : "email", key : "email" }
 *     ];
 *
 * Every row also has `is_primary` and `sort_order`. The rows have no version
 * of their own: the service writes the contact on every change, so its
 * version catches a stale edit of the list too.
 */
component extends="core.models.persistence.BaseRepository" {

	variables.TABLE  = "";
	variables.FIELDS = [];

	/**
	 * contact id (as a string) -> array of rows, primary first.
	 */
	struct function listFor( required numeric firmId, required array contactIds ){
		var found = {};

		if ( arguments.contactIds.isEmpty() ) {
			return found;
		}

		var columns = [ "id", "contact_id", "is_primary" ];

		for ( var field in variables.FIELDS ) {
			columns.append( field.column );
		}

		for ( var row in variables.query
			.from( variables.TABLE )
			.select( columns )
			.where( "firm_id", arguments.firmId )
			.whereIn( "contact_id", arguments.contactIds )
			.orderBy( "contact_id" )
			.orderBy( "is_primary", "desc" )
			.orderBy( "sort_order" )
			.orderBy( "id" )
			.get() ) {
			var key = toString( row.contact_id );

			if ( !structKeyExists( found, key ) ) {
				found[ key ] = [];
			}

			var record = { "id" : javacast( "long", row.id ), "isPrimary" : val( row.is_primary ) == 1 };

			for ( var definition in variables.FIELDS ) {
				var raw = structKeyExists( row, definition.column ) ? row[ definition.column ] : "";

				if ( isNull( raw ) ) {
					raw = "";
				}

				record[ definition.key ] = raw;
			}

			// Read out, appended, written back: ACF arrays are values.
			var list = found[ key ];
			list.append( record );
			found[ key ] = list;
		}

		return found;
	}

	/**
	 * Set a contact's list to exactly these rows, in this order.
	 *
	 * @rows camelCase keys as in FIELDS, plus isPrimary.
	 */
	function replaceFor( required numeric firmId, required numeric contactId, required array rows ){
		variables.query
			.from( variables.TABLE )
			.where( "firm_id", arguments.firmId )
			.where( "contact_id", arguments.contactId )
			.delete();

		var stamp    = now();
		var position = 0;

		for ( var given in arguments.rows ) {
			position++;

			var columns = {
				"firm_id"    : arguments.firmId,
				"contact_id" : arguments.contactId,
				"is_primary" : { value : given.isPrimary ? 1 : 0, cfsqltype : "cf_sql_tinyint" },
				"sort_order" : { value : position, cfsqltype : "cf_sql_integer" },
				"created_at" : { value : stamp, cfsqltype : "cf_sql_timestamp" },
				"updated_at" : { value : stamp, cfsqltype : "cf_sql_timestamp" }
			};

			for ( var field in variables.FIELDS ) {
				var text = given[ field.key ] ?: "";

				columns[ field.column ] = { value : text, cfsqltype : "cf_sql_varchar", null : !len( text ) };
			}

			variables.query.from( variables.TABLE ).insert( columns );
		}

		return this;
	}

}
