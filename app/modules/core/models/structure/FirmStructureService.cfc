/**
 * Offices, departments and job titles: the firm's own reference lists.
 *
 * One service for the three because they behave the same way: a name that is
 * unique in the firm, an active flag, and no deletion while anyone uses it. The
 * `kind` argument picks the list; each kind declares the fields it accepts and
 * their limits, which is all that differs.
 *
 * Deleting something in use is refused here rather than by the database: a
 * RESTRICT foreign key between two firm-owned tables would also stop the firm
 * itself being deleted (see the migration for the test that showed it).
 * Deactivate instead, which keeps history and hides it from new assignments.
 */
component singleton {

	property name="offices"     inject="OfficeRepository@core";
	property name="departments" inject="DepartmentRepository@core";
	property name="jobTitles"   inject="JobTitleRepository@core";

	// kind -> accepted fields. `max` is the column length; `email` checks shape.
	variables.KINDS = {
		"office" : {
			label  : "office",
			fields : {
				"name"     : { max : 150, required : true },
				"code"     : { max : 20 },
				"street"   : { max : 255 },
				"suburb"   : { max : 100 },
				"state"    : { max : 50 },
				"postcode" : { max : 10 },
				"phone"    : { max : 50 },
				"email"    : { max : 191, email : true },
				"isActive" : { boolean : true }
			}
		},
		"department" : {
			label  : "department",
			fields : {
				"name"        : { max : 150, required : true },
				"description" : { max : 255 },
				"isActive"    : { boolean : true }
			}
		},
		"jobTitle" : {
			label  : "job title",
			fields : {
				"name"        : { max : 150, required : true },
				"description" : { max : 255 },
				"isActive"    : { boolean : true }
			}
		}
	};

	array function list( required string kind, required numeric firmId ){
		return repositoryFor( arguments.kind ).listForFirm( arguments.firmId );
	}

	/**
	 * @return The record, or an empty struct when this firm has none with that id.
	 */
	struct function get( required string kind, required numeric firmId, required numeric id ){
		return repositoryFor( arguments.kind ).findInFirm( arguments.firmId, arguments.id );
	}

	/**
	 * @throws Structure.InvalidRecord     a field is missing or unusable (named in extendedInfo)
	 * @throws Records.AlreadyExists       the name or code is already used in this firm
	 */
	struct function create( required string kind, required numeric firmId, required struct input ){
		var data = clean( arguments.kind, arguments.input, true );

		return repositoryFor( arguments.kind ).insert( arguments.firmId, data );
	}

	/**
	 * @throws Structure.NotFound
	 * @throws Persistence.Stale
	 */
	struct function update(
		required string kind,
		required numeric firmId,
		required numeric id,
		required numeric version,
		required struct input
	){
		var repository = repositoryFor( arguments.kind );

		if ( repository.findInFirm( arguments.firmId, arguments.id ).isEmpty() ) {
			throw( type = "Structure.NotFound", message = "No such #variables.KINDS[ arguments.kind ].label#." );
		}

		return repository.updateInFirm(
			arguments.firmId,
			arguments.id,
			arguments.version,
			clean( arguments.kind, arguments.input, false )
		);
	}

	/**
	 * @throws Structure.NotFound
	 * @throws Structure.RecordInUse while any staff member uses it
	 */
	function delete( required string kind, required numeric firmId, required numeric id ){
		var repository = repositoryFor( arguments.kind );
		var label      = variables.KINDS[ arguments.kind ].label;

		if ( repository.findInFirm( arguments.firmId, arguments.id ).isEmpty() ) {
			throw( type = "Structure.NotFound", message = "No such #label#." );
		}

		var uses = repository.countUses( arguments.firmId, arguments.id );

		if ( uses > 0 ) {
			throw(
				type    = "Structure.RecordInUse",
				message = "This #label# is used by #uses# staff record(s). Make it inactive instead, or move them first."
			);
		}

		repository.deleteInFirm( arguments.firmId, arguments.id );

		return this;
	}

	/* ----------------------------------------------------------- internals */

	private function repositoryFor( required string kind ){
		switch ( arguments.kind ) {
			case "office":
				return variables.offices;
			case "department":
				return variables.departments;
			case "jobTitle":
				return variables.jobTitles;
		}

		throw( type = "Structure.UnknownKind", message = "Unknown kind [#arguments.kind#]." );
	}

	/**
	 * Only the fields the kind accepts, trimmed and checked.
	 *
	 * @isCreate Required fields must be present on a create; on an update only
	 *           what was sent is checked.
	 */
	private struct function clean( required string kind, required struct input, required boolean isCreate ){
		var rules = variables.KINDS[ arguments.kind ].fields;
		var data  = {};

		for ( var field in rules ) {
			var rule = rules[ field ];

			if ( !structKeyExists( arguments.input, field ) ) {
				if ( arguments.isCreate && ( rule.required ?: false ) ) {
					invalid( field, "This field is required." );
				}
				continue;
			}

			var given = arguments.input[ field ];

			if ( rule.boolean ?: false ) {
				if ( !isSimpleValue( given ) || !isBoolean( given ) ) {
					invalid( field, "Must be true or false." );
				}
				data[ field ] = given ? true : false;
				continue;
			}

			if ( !isSimpleValue( given ) ) {
				invalid( field, "Must be text." );
			}

			var text = trim( given );

			if ( ( rule.required ?: false ) && !len( text ) ) {
				invalid( field, "This field is required." );
			}

			if ( len( text ) > rule.max ) {
				invalid( field, "Must be #rule.max# characters or fewer." );
			}

			if ( ( rule.email ?: false ) && len( text ) && !isValid( "email", text ) ) {
				invalid( field, "[#text#] is not a usable email address." );
			}

			data[ field ] = text;
		}

		return data;
	}

	private function invalid( required string field, required string message ){
		throw( type = "Structure.InvalidRecord", message = arguments.message, extendedInfo = arguments.field );
	}

}
