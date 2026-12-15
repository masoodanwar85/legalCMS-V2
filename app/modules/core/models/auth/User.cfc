/**
 * A person who can sign in.
 *
 * Tenancy is carried by `firmId` alone: a user with no firm is the platform
 * super admin, and every other user belongs to exactly one firm. There is no
 * separate flag to fall out of step with it.
 *
 * State only — no persistence, no hashing, no request awareness.
 */
component accessors="true" {

	property name="id"           type="numeric";
	property name="firmId"       type="numeric";
	property name="name"         type="string";
	property name="email"        type="string";
	property name="passwordHash" type="string";
	property name="status"       type="string";
	property name="version"   type="numeric";
	property name="createdAt";
	property name="updatedAt";

	this.STATUS_ACTIVE   = "active";
	this.STATUS_INACTIVE = "inactive";

	function init(){
		variables.status  = this.STATUS_ACTIVE;
		variables.version = 1;
		return this;
	}

	/**
	 * A user belonging to no firm is the platform super admin, and reaches
	 * every tenant. See AuthorizationService.
	 */
	boolean function isSuperAdmin(){
		return isNull( variables.firmId );
	}

	boolean function isActive(){
		return variables.status == this.STATUS_ACTIVE;
	}

	/**
	 * Can this user act within the given firm at all?
	 *
	 * Answers the tenancy question only. Whether they may perform a particular
	 * action there is AuthorizationService's business.
	 */
	boolean function belongsToFirm( required numeric firmId ){
		if ( isSuperAdmin() ) {
			return true;
		}

		return variables.firmId == arguments.firmId;
	}

	/**
	 * Never includes the password hash. This is the struct that will feed API
	 * responses and views, and a hash has no business in either.
	 */
	struct function getMemento(){
		return {
			"id"           : variables.id,
			"firmId"       : isNull( variables.firmId ) ? "" : variables.firmId,
			"isSuperAdmin" : isSuperAdmin(),
			"name"         : variables.name,
			"email"        : variables.email,
			"status"       : variables.status,
			// javacast: ACF serialises a CFML number as a double, `2.0`.
			"version"      : javacast( "int", variables.version ),
			"createdAt"    : isNull( variables.createdAt ) ? "" : dateTimeFormat( variables.createdAt, "iso" ),
			"updatedAt"    : isNull( variables.updatedAt ) ? "" : dateTimeFormat( variables.updatedAt, "iso" )
		};
	}

}
