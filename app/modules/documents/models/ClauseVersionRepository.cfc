/** The versions of a clause's text. See TextVersionRepository. */
component singleton extends="documents.models.TextVersionRepository" {

	variables.TABLE  = "clause_versions";
	variables.PARENT = "clause_id";

	// After the parent's pseudo-constructor, so its FIELDS are there to extend.
	variables.FIELDS = duplicate( variables.FIELDS );
	arrayPrepend( variables.FIELDS, { column : "clause_id", key : "clauseId", type : "id" } );

}
