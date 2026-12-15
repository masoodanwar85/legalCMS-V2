/**
 * Relationships between two contacts of one firm, read as "<contact> is
 * <relationship> of <related contact>".
 */
component singleton extends="core.models.persistence.BaseRepository" {

	variables.SELECT = [
		"r.id",
		"r.contact_id",
		"r.related_contact_id",
		"r.relationship",
		"r.description",
		"r.created_at",
		"c.display_name AS contact_name",
		"rc.display_name AS related_contact_name"
	];

	/** Every relationship the contact is on, in either direction. */
	array function listForContact( required numeric firmId, required numeric contactId ){
		var records = [];

		for ( var row in baseQuery( arguments.firmId )
			.whereRaw( "( r.contact_id = ? OR r.related_contact_id = ? )", [ arguments.contactId, arguments.contactId ] )
			.orderBy( "r.id" )
			.get() ) {
			records.append( toRecord( row ) );
		}

		return records;
	}

	/**
	 * @return The relationship, or an empty struct when the firm has none with that id.
	 */
	struct function findInFirm( required numeric firmId, required numeric id ){
		var row = baseQuery( arguments.firmId ).where( "r.id", arguments.id ).first();

		return row.isEmpty() ? {} : toRecord( row );
	}

	/** Whether this exact relationship is already recorded, in the given direction. */
	boolean function exists(
		required numeric firmId,
		required numeric contactId,
		required numeric relatedContactId,
		required string relationship
	){
		return variables.query
			.from( "contact_relationships" )
			.where( "firm_id", arguments.firmId )
			.where( "contact_id", arguments.contactId )
			.where( "related_contact_id", arguments.relatedContactId )
			.where( "relationship", arguments.relationship )
			.count() > 0;
	}

	struct function insert( required numeric firmId, required struct data ){
		var result = variables.query
			.from( "contact_relationships" )
			.insert( {
				"firm_id"            : arguments.firmId,
				"contact_id"         : arguments.data.contactId,
				"related_contact_id" : arguments.data.relatedContactId,
				"relationship"       : arguments.data.relationship,
				"description"        : {
					value     : arguments.data.description,
					cfsqltype : "cf_sql_varchar",
					null      : !len( arguments.data.description )
				},
				"created_at" : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );

		return findInFirm( arguments.firmId, generatedKey( result, "contact_relationships" ) );
	}

	function deleteInFirm( required numeric firmId, required numeric id ){
		variables.query
			.from( "contact_relationships" )
			.where( "firm_id", arguments.firmId )
			.where( "id", arguments.id )
			.delete();

		return this;
	}

	/* ----------------------------------------------------------- internals */

	private function baseQuery( required numeric firmId ){
		return variables.query
			.from( "contact_relationships AS r" )
			.join( "contacts AS c", "c.id", "r.contact_id" )
			.join( "contacts AS rc", "rc.id", "r.related_contact_id" )
			.select( variables.SELECT )
			.where( "r.firm_id", arguments.firmId );
	}

	private struct function toRecord( required struct row ){
		var description = structKeyExists( arguments.row, "description" ) ? arguments.row.description : "";

		if ( isNull( description ) ) {
			description = "";
		}

		return {
			"id"                 : javacast( "long", arguments.row.id ),
			"contactId"          : javacast( "long", arguments.row.contact_id ),
			"contactName"        : arguments.row.contact_name,
			"relatedContactId"   : javacast( "long", arguments.row.related_contact_id ),
			"relatedContactName" : arguments.row.related_contact_name,
			"relationship"       : arguments.row.relationship,
			"description"        : description,
			"createdAt"          : dateTimeFormat( arguments.row.created_at, "iso" )
		};
	}

}
