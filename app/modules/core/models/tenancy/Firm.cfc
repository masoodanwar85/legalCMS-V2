/**
 * A law firm: the tenant.
 *
 * A plain state object: no persistence, no rendering, no request awareness,
 * so the REST API, scheduled tasks and tests all use it unchanged.
 */
component accessors="true" {

	property name="id"        type="numeric";
	property name="name"      type="string";
	property name="slug"      type="string";
	property name="status"    type="string";
	property name="timezone"  type="string";
	property name="locale"    type="string";
	property name="version"   type="numeric";
	property name="createdAt";
	property name="updatedAt";

	// The only statuses recognised so far. Mirrored by a CHECK constraint on `firms`.
	this.STATUS_ACTIVE   = "active";
	this.STATUS_INACTIVE = "inactive";

	function init(){
		variables.status   = this.STATUS_ACTIVE;
		variables.timezone = "Australia/Sydney";
		variables.locale   = "en_AU";
		variables.version  = 1;
		return this;
	}

	boolean function isActive(){
		return variables.status == this.STATUS_ACTIVE;
	}

	/**
	 * Serialisation-friendly representation, for views and future API responses.
	 */
	struct function getMemento(){
		return {
			"id"        : variables.id,
			"name"      : variables.name,
			"slug"      : variables.slug,
			"status"    : variables.status,
			"timezone"  : variables.timezone,
			"locale"    : variables.locale,
			// javacast: ACF serialises a CFML number as a double, `2.0`.
			"version"   : javacast( "int", variables.version ),
			"createdAt" : isNull( variables.createdAt ) ? "" : dateTimeFormat( variables.createdAt, "iso" ),
			"updatedAt" : isNull( variables.updatedAt ) ? "" : dateTimeFormat( variables.updatedAt, "iso" )
		};
	}

}
