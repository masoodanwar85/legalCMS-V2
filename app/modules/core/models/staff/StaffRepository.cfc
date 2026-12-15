/**
 * Staff, and which offices and departments each person belongs to.
 *
 * See FirmRecordRepository for the record shape. The assignment tables carry
 * `firm_id` with composite foreign keys, so the database itself refuses an
 * office or department from another firm.
 */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "staff";
	variables.ORDER_BY = [ "last_name", "first_name" ];
	variables.FIELDS   = [
		{ column : "user_id",        key : "userId",        type : "id" },
		{ column : "job_title_id",   key : "jobTitleId",    type : "id" },
		{ column : "first_name",     key : "firstName",     type : "string" },
		{ column : "last_name",      key : "lastName",      type : "string" },
		{ column : "preferred_name", key : "preferredName", type : "string" },
		{ column : "initials",       key : "initials",      type : "string" },
		{ column : "email",          key : "email",         type : "string" },
		{ column : "phone",          key : "phone",         type : "string" },
		{ column : "is_fee_earner",  key : "isFeeEarner",   type : "bool" },
		{ column : "status",         key : "status",        type : "string" },
		{ column : "started_on",     key : "startedOn",     type : "date" },
		{ column : "ended_on",       key : "endedOn",       type : "date" }
	];

	/**
	 * The staff record linked to a login, in this firm, or an empty struct.
	 */
	struct function findByUserId( required numeric firmId, required numeric userId ){
		var row = variables.query
			.from( variables.TABLE )
			.select( [ "id" ] )
			.where( "firm_id", arguments.firmId )
			.where( "user_id", arguments.userId )
			.first();

		return row.isEmpty() ? {} : findInFirm( arguments.firmId, row.id );
	}

	/**
	 * Offices for these staff: `[ { staffId, id, name, isPrimary } ]`.
	 * One query for a page of staff, not one per person.
	 */
	array function officesFor( required numeric firmId, required array staffIds ){
		if ( arguments.staffIds.isEmpty() ) {
			return [];
		}

		var found = [];

		for ( var row in variables.query
			.from( "staff_offices AS so" )
			.join( "firm_offices AS o", "o.id", "so.office_id" )
			.select( [ "so.staff_id", "so.office_id", "so.is_primary", "o.name" ] )
			.where( "so.firm_id", arguments.firmId )
			.whereIn( "so.staff_id", arguments.staffIds )
			.orderBy( "so.is_primary", "desc" )
			.orderBy( "o.name" )
			.get() ) {
			found.append( {
				"staffId"   : val( row.staff_id ),
				"id"        : javacast( "long", row.office_id ),
				"name"      : row.name,
				"isPrimary" : val( row.is_primary ) == 1
			} );
		}

		return found;
	}

	/**
	 * Departments for these staff: `[ { staffId, id, name } ]`.
	 */
	array function departmentsFor( required numeric firmId, required array staffIds ){
		if ( arguments.staffIds.isEmpty() ) {
			return [];
		}

		var found = [];

		for ( var row in variables.query
			.from( "staff_departments AS sd" )
			.join( "departments AS d", "d.id", "sd.department_id" )
			.select( [ "sd.staff_id", "sd.department_id", "d.name" ] )
			.where( "sd.firm_id", arguments.firmId )
			.whereIn( "sd.staff_id", arguments.staffIds )
			.orderBy( "d.name" )
			.get() ) {
			found.append( {
				"staffId" : val( row.staff_id ),
				"id"      : javacast( "long", row.department_id ),
				"name"    : row.name
			} );
		}

		return found;
	}

	/**
	 * Set a person's offices to exactly this list.
	 *
	 * @primaryOfficeId Must be one of `officeIds`; 0 when the list is empty.
	 */
	function replaceOffices(
		required numeric firmId,
		required numeric staffId,
		required array officeIds,
		required numeric primaryOfficeId
	){
		variables.query
			.from( "staff_offices" )
			.where( "firm_id", arguments.firmId )
			.where( "staff_id", arguments.staffId )
			.delete();

		var stamp = now();

		for ( var officeId in arguments.officeIds ) {
			variables.query
				.from( "staff_offices" )
				.insert( {
					"staff_id"   : arguments.staffId,
					"office_id"  : officeId,
					"firm_id"    : arguments.firmId,
					"is_primary" : { value : officeId == arguments.primaryOfficeId ? 1 : 0, cfsqltype : "cf_sql_tinyint" },
					"created_at" : { value : stamp, cfsqltype : "cf_sql_timestamp" }
				} );
		}

		return this;
	}

	function replaceDepartments(
		required numeric firmId,
		required numeric staffId,
		required array departmentIds
	){
		variables.query
			.from( "staff_departments" )
			.where( "firm_id", arguments.firmId )
			.where( "staff_id", arguments.staffId )
			.delete();

		var stamp = now();

		for ( var departmentId in arguments.departmentIds ) {
			variables.query
				.from( "staff_departments" )
				.insert( {
					"staff_id"      : arguments.staffId,
					"department_id" : departmentId,
					"firm_id"       : arguments.firmId,
					"created_at"    : { value : stamp, cfsqltype : "cf_sql_timestamp" }
				} );
		}

		return this;
	}

}
