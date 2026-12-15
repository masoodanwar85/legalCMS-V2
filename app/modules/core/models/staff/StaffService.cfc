/**
 * The firm's staff and their practising certificates (plan module A02).
 *
 * A staff member is a person the firm records work against. They may have no
 * login (`userId` empty), and keep their record after leaving (`status`
 * inactive, `endedOn` set), because matters and time will point at them.
 *
 * Offices, departments and the job title must belong to the same firm. The
 * database refuses a cross-firm office or department through its composite
 * keys; this checks first so the answer is a clear 422 naming the field, and
 * checks the job title and login, which have single-column keys.
 *
 * Something inactive (an office, a department, a job title) cannot be newly
 * given to someone, but stays on the people who already have it.
 */
component singleton {

	property name="staff"        inject="StaffRepository@core";
	property name="certificates" inject="PractisingCertificateRepository@core";
	property name="offices"      inject="OfficeRepository@core";
	property name="departments"  inject="DepartmentRepository@core";
	property name="jobTitles"    inject="JobTitleRepository@core";
	property name="users"        inject="UserRepository@core";

	variables.TEXT_FIELDS = {
		"firstName"     : { max : 100, required : true },
		"lastName"      : { max : 100, required : true },
		"preferredName" : { max : 100 },
		"initials"      : { max : 10 },
		"email"         : { max : 191, email : true },
		"phone"         : { max : 50 }
	};

	/* ------------------------------------------------------------------ staff */

	numeric function count( required numeric firmId ){
		return variables.staff.countForFirm( arguments.firmId );
	}

	/**
	 * A page of staff, each with offices, departments, job title and login.
	 */
	array function list( required numeric firmId, numeric limit = 25, numeric offset = 0 ){
		return withDetails(
			arguments.firmId,
			variables.staff.listForFirm( arguments.firmId, arguments.limit, arguments.offset )
		);
	}

	/**
	 * One person with details and certificates, or an empty struct.
	 */
	struct function get( required numeric firmId, required numeric id ){
		var record = variables.staff.findInFirm( arguments.firmId, arguments.id );

		if ( record.isEmpty() ) {
			return {};
		}

		var detailed = withDetails( arguments.firmId, [ record ] )[ 1 ];

		detailed[ "certificates" ] = variables.certificates.listForStaff( arguments.firmId, arguments.id );

		return detailed;
	}

	/**
	 * @input firstName, lastName, and optionally preferredName, initials, email,
	 *        phone, isFeeEarner, status, startedOn, endedOn, userId, jobTitleId,
	 *        officeIds, primaryOfficeId, departmentIds.
	 *
	 * @throws Staff.InvalidStaff (field in extendedInfo), Records.AlreadyExists
	 */
	struct function create( required numeric firmId, required struct input ){
		var data = cleanFields( arguments.firmId, arguments.input, {}, true );
		var created = {};

		transaction {
			created = variables.staff.insert( arguments.firmId, data );
			saveAssignments( arguments.firmId, created.id, arguments.input, {} );
		}

		return get( arguments.firmId, created.id );
	}

	/**
	 * Only the fields sent change. `officeIds` and `departmentIds`, when sent,
	 * replace the lists.
	 *
	 * @throws Staff.NotFound, Staff.InvalidStaff, Persistence.Stale
	 */
	struct function update(
		required numeric firmId,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = get( arguments.firmId, arguments.id );

		if ( current.isEmpty() ) {
			throw( type = "Staff.NotFound", message = "No such staff member." );
		}

		var data = cleanFields( arguments.firmId, arguments.input, current, false );

		transaction {
			// Always written, so the version moves even when only the offices
			// or departments changed, and a stale edit of those is caught too.
			variables.staff.updateInFirm( arguments.firmId, arguments.id, arguments.version, data );
			saveAssignments( arguments.firmId, arguments.id, arguments.input, current );
		}

		return get( arguments.firmId, arguments.id );
	}

	/* ----------------------------------------------------------- certificates */

	array function listCertificates( required numeric firmId, required numeric staffId ){
		return variables.certificates.listForStaff( arguments.firmId, arguments.staffId );
	}

	struct function getCertificate( required numeric firmId, required numeric id ){
		return variables.certificates.findInFirm( arguments.firmId, arguments.id );
	}

	/**
	 * @input staffId, jurisdiction, validFrom, validTo, and optionally category,
	 *        certificateNumber, conditions.
	 *
	 * @throws Staff.InvalidCertificate (field in extendedInfo)
	 */
	struct function createCertificate( required numeric firmId, required struct input ){
		if ( !structKeyExists( arguments.input, "staffId" )
			|| !isSimpleValue( arguments.input.staffId )
			|| !isNumeric( arguments.input.staffId )
			|| variables.staff.findInFirm( arguments.firmId, val( arguments.input.staffId ) ).isEmpty()
		) {
			throwCertificate( "staffId", "Choose a staff member of this firm." );
		}

		var data = cleanCertificate( arguments.input, {}, true );

		data[ "staffId" ] = val( arguments.input.staffId );

		return variables.certificates.insert( arguments.firmId, data );
	}

	/**
	 * The person a certificate belongs to cannot be changed: a certificate is
	 * someone's, and moving it would rewrite their history.
	 *
	 * @throws Staff.CertificateNotFound, Staff.InvalidCertificate, Persistence.Stale
	 */
	struct function updateCertificate(
		required numeric firmId,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = variables.certificates.findInFirm( arguments.firmId, arguments.id );

		if ( current.isEmpty() ) {
			throw( type = "Staff.CertificateNotFound", message = "No such practising certificate." );
		}

		return variables.certificates.updateInFirm(
			arguments.firmId,
			arguments.id,
			arguments.version,
			cleanCertificate( arguments.input, current, false )
		);
	}

	/* -------------------------------------------------------------- internals */

	/**
	 * Attach offices, departments, job title and login to each record.
	 */
	private array function withDetails( required numeric firmId, required array records ){
		var ids = [];

		for ( var entry in arguments.records ) {
			ids.append( entry.id );
		}

		var officeRows     = variables.staff.officesFor( arguments.firmId, ids );
		var departmentRows = variables.staff.departmentsFor( arguments.firmId, ids );
		var titles         = {};

		for ( var title in variables.jobTitles.listForFirm( arguments.firmId ) ) {
			titles[ title.id ] = title;
		}

		var detailed = [];

		for ( var record in arguments.records ) {
			var item         = duplicate( record );
			var staffOffices = [];
			var staffDepts   = [];

			for ( var officeRow in officeRows ) {
				if ( officeRow.staffId == record.id ) {
					staffOffices.append( { "id" : officeRow.id, "name" : officeRow.name, "isPrimary" : officeRow.isPrimary } );
				}
			}

			for ( var deptRow in departmentRows ) {
				if ( deptRow.staffId == record.id ) {
					staffDepts.append( { "id" : deptRow.id, "name" : deptRow.name } );
				}
			}

			item[ "displayName" ] = displayName( record );
			item[ "offices" ]     = staffOffices;
			item[ "departments" ] = staffDepts;
			item[ "jobTitle" ]    = "";

			if ( len( record.jobTitleId ) && structKeyExists( titles, record.jobTitleId ) ) {
				item[ "jobTitle" ] = { "id" : record.jobTitleId, "name" : titles[ record.jobTitleId ].name };
			}

			item[ "user" ] = "";

			if ( len( record.userId ) ) {
				var login = variables.users.findById( record.userId );

				if ( !isNull( login ) ) {
					item[ "user" ] = { "id" : record.userId, "name" : login.getName(), "email" : login.getEmail() };
				}
			}

			detailed.append( item );
		}

		return detailed;
	}

	private string function displayName( required struct record ){
		var first = len( arguments.record.preferredName ) ? arguments.record.preferredName : arguments.record.firstName;

		return trim( first & " " & arguments.record.lastName );
	}

	/**
	 * The staff row's own fields, checked.
	 *
	 * @current The record as it is, for an update; empty for a create.
	 */
	private struct function cleanFields(
		required numeric firmId,
		required struct input,
		required struct current,
		required boolean isCreate
	){
		var data = {};

		for ( var field in variables.TEXT_FIELDS ) {
			var rule = variables.TEXT_FIELDS[ field ];

			if ( !structKeyExists( arguments.input, field ) ) {
				if ( arguments.isCreate && ( rule.required ?: false ) ) {
					throwStaff( field, "This field is required." );
				}
				continue;
			}

			if ( !isSimpleValue( arguments.input[ field ] ) ) {
				throwStaff( field, "Must be text." );
			}

			var text = trim( arguments.input[ field ] );

			if ( ( rule.required ?: false ) && !len( text ) ) {
				throwStaff( field, "This field is required." );
			}

			if ( len( text ) > rule.max ) {
				throwStaff( field, "Must be #rule.max# characters or fewer." );
			}

			if ( ( rule.email ?: false ) && len( text ) && !isValid( "email", text ) ) {
				throwStaff( field, "[#text#] is not a usable email address." );
			}

			data[ field ] = field == "initials" ? uCase( text ) : text;
		}

		if ( structKeyExists( arguments.input, "isFeeEarner" ) ) {
			if ( !isSimpleValue( arguments.input.isFeeEarner ) || !isBoolean( arguments.input.isFeeEarner ) ) {
				throwStaff( "isFeeEarner", "Must be true or false." );
			}
			data[ "isFeeEarner" ] = arguments.input.isFeeEarner ? true : false;
		}

		if ( structKeyExists( arguments.input, "status" ) ) {
			if ( !isSimpleValue( arguments.input.status ) || !listFind( "active,inactive", arguments.input.status ) ) {
				throwStaff( "status", "Must be active or inactive." );
			}
			data[ "status" ] = arguments.input.status;
		}

		for ( var dateField in [ "startedOn", "endedOn" ] ) {
			if ( structKeyExists( arguments.input, dateField ) ) {
				data[ dateField ] = cleanDate( arguments.input[ dateField ], dateField, false, "Staff.InvalidStaff" );
			}
		}

		var startedOn = structKeyExists( data, "startedOn" ) ? data.startedOn : ( arguments.current.startedOn ?: "" );
		var endedOn   = structKeyExists( data, "endedOn" ) ? data.endedOn : ( arguments.current.endedOn ?: "" );

		// `yyyy-mm-dd` strings sort in date order; `compare` keeps CFML from
		// guessing at a date conversion.
		if ( len( startedOn ) && len( endedOn ) && compare( endedOn, startedOn ) < 0 ) {
			throwStaff( "endedOn", "Cannot be before the start date." );
		}

		if ( structKeyExists( arguments.input, "jobTitleId" ) ) {
			data[ "jobTitleId" ] = checkJobTitle( arguments.firmId, arguments.input.jobTitleId, arguments.current );
		}

		if ( structKeyExists( arguments.input, "userId" ) ) {
			data[ "userId" ] = checkLogin( arguments.firmId, arguments.input.userId, arguments.current );
		}

		return data;
	}

	/**
	 * @return The job title id, or 0 to clear it.
	 */
	private numeric function checkJobTitle( required numeric firmId, required any given, required struct current ){
		if ( !isSimpleValue( arguments.given ) || ( len( arguments.given ) && !isNumeric( arguments.given ) ) ) {
			throwStaff( "jobTitleId", "Must be a job title id." );
		}

		var titleId = val( arguments.given );

		if ( titleId <= 0 ) {
			return 0;
		}

		var title = variables.jobTitles.findInFirm( arguments.firmId, titleId );

		if ( title.isEmpty() ) {
			throwStaff( "jobTitleId", "That is not one of this firm's job titles." );
		}

		// Keeping an inactive title someone already has is fine; giving it anew is not.
		if ( !title.isActive && titleId != val( arguments.current.jobTitleId ?: 0 ) ) {
			throwStaff( "jobTitleId", "That job title is inactive." );
		}

		return titleId;
	}

	/**
	 * @return The user id, or 0 to unlink.
	 */
	private numeric function checkLogin( required numeric firmId, required any given, required struct current ){
		if ( !isSimpleValue( arguments.given ) || ( len( arguments.given ) && !isNumeric( arguments.given ) ) ) {
			throwStaff( "userId", "Must be a user id." );
		}

		var userId = val( arguments.given );

		if ( userId <= 0 ) {
			return 0;
		}

		var login = variables.users.findById( userId );

		// Another firm's user, or the platform super admin, looks the same as
		// no user at all: the answer must not reveal that the id exists.
		if ( isNull( login ) || login.isSuperAdmin() || !login.belongsToFirm( arguments.firmId ) ) {
			throwStaff( "userId", "That is not one of this firm's users." );
		}

		var linked = variables.staff.findByUserId( arguments.firmId, userId );

		if ( !linked.isEmpty() && linked.id != val( arguments.current.id ?: 0 ) ) {
			throwStaff( "userId", "That user is already linked to #displayName( linked )#." );
		}

		return userId;
	}

	/**
	 * Replace offices and departments when they were sent.
	 */
	private function saveAssignments(
		required numeric firmId,
		required numeric staffId,
		required struct input,
		required struct current
	){
		if ( structKeyExists( arguments.input, "officeIds" ) ) {
			var officeIds = cleanIds( arguments.input.officeIds, "officeIds" );
			var had       = [];
			var before    = structKeyExists( arguments.current, "offices" ) ? arguments.current.offices : [];

			for ( var office in before ) {
				had.append( office.id );
			}

			checkAssignable( arguments.firmId, variables.offices, officeIds, had, "officeIds", "office" );

			var primaryId = officeIds.isEmpty() ? 0 : officeIds[ 1 ];

			if ( structKeyExists( arguments.input, "primaryOfficeId" ) && val( arguments.input.primaryOfficeId ) > 0 ) {
				primaryId = val( arguments.input.primaryOfficeId );

				if ( !officeIds.find( primaryId ) ) {
					throwStaff( "primaryOfficeId", "The primary office must be one of the person's offices." );
				}
			}

			variables.staff.replaceOffices( arguments.firmId, arguments.staffId, officeIds, primaryId );
		}

		if ( structKeyExists( arguments.input, "departmentIds" ) ) {
			var departmentIds = cleanIds( arguments.input.departmentIds, "departmentIds" );
			var hadDepts      = [];
			var beforeDepts   = structKeyExists( arguments.current, "departments" ) ? arguments.current.departments : [];

			for ( var department in beforeDepts ) {
				hadDepts.append( department.id );
			}

			checkAssignable( arguments.firmId, variables.departments, departmentIds, hadDepts, "departmentIds", "department" );
			variables.staff.replaceDepartments( arguments.firmId, arguments.staffId, departmentIds );
		}

		return this;
	}

	/**
	 * Every id must be this firm's, and any newly given one must be active.
	 */
	private function checkAssignable(
		required numeric firmId,
		required any repository,
		required array ids,
		required array had,
		required string field,
		required string label
	){
		var inFirm = arguments.repository.idsInFirm( arguments.firmId, arguments.ids );

		if ( inFirm.len() != arguments.ids.len() ) {
			throwStaff( arguments.field, "Every #arguments.label# must be one of this firm's." );
		}

		for ( var id in arguments.ids ) {
			if ( arguments.had.find( id ) ) {
				continue;
			}

			var record = arguments.repository.findInFirm( arguments.firmId, id );

			if ( !record.isActive ) {
				throwStaff( arguments.field, "The #arguments.label# [#record.name#] is inactive." );
			}
		}

		return this;
	}

	/**
	 * An array of positive whole numbers, without repeats.
	 */
	private array function cleanIds( required any given, required string field ){
		if ( !isArray( arguments.given ) ) {
			throwStaff( arguments.field, "Must be a list of ids." );
		}

		var ids = [];

		for ( var item in arguments.given ) {
			if ( !isSimpleValue( item ) || !isNumeric( item ) || val( item ) <= 0 || val( item ) != int( val( item ) ) ) {
				throwStaff( arguments.field, "Must be a list of ids." );
			}

			if ( !ids.find( val( item ) ) ) {
				ids.append( val( item ) );
			}
		}

		return ids;
	}

	/**
	 * A `yyyy-mm-dd` date, or empty to clear it when not required.
	 */
	private string function cleanDate(
		required any given,
		required string field,
		required boolean mandatory,
		required string errorType
	){
		if ( !isSimpleValue( arguments.given ) ) {
			throw( type = arguments.errorType, message = "Must be a date (yyyy-mm-dd).", extendedInfo = arguments.field );
		}

		var text = trim( arguments.given );

		if ( !len( text ) ) {
			if ( arguments.mandatory ) {
				throw( type = arguments.errorType, message = "This field is required.", extendedInfo = arguments.field );
			}
			return "";
		}

		// Shape first: `isDate()` alone accepts "1/2/26", which reads as a
		// different day in Sydney than in New York.
		if ( !reFind( "^\d{4}-\d{2}-\d{2}$", text ) || !isDate( text ) ) {
			throw( type = arguments.errorType, message = "Must be a date (yyyy-mm-dd).", extendedInfo = arguments.field );
		}

		// A real day: 2026-02-31 is refused rather than rolled into March.
		var parts = listToArray( text, "-" );
		var monthNo = val( parts[ 2 ] );
		var dayNo   = val( parts[ 3 ] );

		if ( monthNo < 1 || monthNo > 12 || dayNo < 1 || dayNo > daysInMonth( createDate( val( parts[ 1 ] ), monthNo, 1 ) ) ) {
			throw( type = arguments.errorType, message = "That date does not exist.", extendedInfo = arguments.field );
		}

		return text;
	}

	private struct function cleanCertificate( required struct input, required struct current, required boolean isCreate ){
		var data  = {};
		var rules = {
			"jurisdiction"      : { max : 50, required : true },
			"category"          : { max : 100 },
			"certificateNumber" : { max : 50 },
			"conditions"        : { max : 5000 }
		};

		for ( var field in rules ) {
			var rule = rules[ field ];

			if ( !structKeyExists( arguments.input, field ) ) {
				if ( arguments.isCreate && ( rule.required ?: false ) ) {
					throwCertificate( field, "This field is required." );
				}
				continue;
			}

			if ( !isSimpleValue( arguments.input[ field ] ) ) {
				throwCertificate( field, "Must be text." );
			}

			var text = trim( arguments.input[ field ] );

			if ( ( rule.required ?: false ) && !len( text ) ) {
				throwCertificate( field, "This field is required." );
			}

			if ( len( text ) > rule.max ) {
				throwCertificate( field, "Must be #rule.max# characters or fewer." );
			}

			data[ field ] = text;
		}

		for ( var dateField in [ "validFrom", "validTo" ] ) {
			if ( structKeyExists( arguments.input, dateField ) ) {
				data[ dateField ] = cleanDate( arguments.input[ dateField ], dateField, true, "Staff.InvalidCertificate" );
			} else if ( arguments.isCreate ) {
				throwCertificate( dateField, "This field is required." );
			}
		}

		var validFrom = structKeyExists( data, "validFrom" ) ? data.validFrom : ( arguments.current.validFrom ?: "" );
		var validTo   = structKeyExists( data, "validTo" ) ? data.validTo : ( arguments.current.validTo ?: "" );

		// `yyyy-mm-dd` strings sort in date order.
		if ( len( validFrom ) && len( validTo ) && compare( validTo, validFrom ) < 0 ) {
			throwCertificate( "validTo", "Cannot be before the start date." );
		}

		return data;
	}

	private function throwStaff( required string field, required string message ){
		throw( type = "Staff.InvalidStaff", message = arguments.message, extendedInfo = arguments.field );
	}

	private function throwCertificate( required string field, required string message ){
		throw( type = "Staff.InvalidCertificate", message = arguments.message, extendedInfo = arguments.field );
	}

}
