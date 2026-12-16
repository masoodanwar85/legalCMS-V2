/** The versions of a template's text. See TextVersionRepository. */
component singleton extends="documents.models.TextVersionRepository" {

	variables.TABLE  = "template_versions";
	variables.PARENT = "template_id";

	// After the parent's pseudo-constructor, so its FIELDS are there to extend.
	variables.FIELDS = duplicate( variables.FIELDS );
	arrayPrepend( variables.FIELDS, { column : "template_id", key : "templateId", type : "id" } );

}
