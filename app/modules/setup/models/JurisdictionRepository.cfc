/**
 * The Australian jurisdictions: one list shared by every firm, seeded by the
 * migration. Not firm-owned, so there is no firm id here and no way to edit
 * it through the API.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	array function listAll(){
		var records = [];

		for ( var row in variables.query
			.from( "jurisdictions" )
			.select( [ "id", "code", "name", "kind", "sort_order", "is_active" ] )
			.orderBy( "sort_order" )
			.orderBy( "id" )
			.get() ) {
			records.append( {
				"id"        : javacast( "long", row.id ),
				"code"      : row.code,
				"name"      : row.name,
				"kind"      : row.kind,
				"sortOrder" : javacast( "int", row.sort_order ),
				"isActive"  : isBoolean( row.is_active ) && row.is_active
			} );
		}

		return records;
	}

}
