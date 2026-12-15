/**
 * A named bundle of permissions, owned by one firm.
 *
 * Roles are per-tenant: each client shapes its own. The permissions a role
 * grants come from the global catalogue — see Permission.
 */
component accessors="true" {

	property name="id"          type="numeric";
	property name="firmId"      type="numeric";
	property name="name"        type="string";
	property name="slug"        type="string";
	property name="description" type="string";
	property name="version"   type="numeric";
	property name="createdAt";
	property name="updatedAt";

	function init(){
		variables.version = 1;
		return this;
	}

	struct function getMemento(){
		return {
			"id"          : variables.id,
			"firmId"      : variables.firmId,
			"name"        : variables.name,
			"slug"        : variables.slug,
			"description" : variables.description ?: "",
			// javacast: ACF serialises a CFML number as a double, `2.0`.
			"version"     : javacast( "int", variables.version ),
			"createdAt"   : isNull( variables.createdAt ) ? "" : dateTimeFormat( variables.createdAt, "iso" ),
			"updatedAt"   : isNull( variables.updatedAt ) ? "" : dateTimeFormat( variables.updatedAt, "iso" )
		};
	}

}
