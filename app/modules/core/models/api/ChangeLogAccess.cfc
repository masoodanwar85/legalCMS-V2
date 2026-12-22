/**
 * Which change-log entries a person may read. The log holds copies of records
 * from every module, so a module that hides records from some people (matters'
 * ethical walls) must be able to hide the copies too. Core cannot know those
 * rules, so modules register from their own `onLoad`:
 *
 *     registerOpen( [ "practice_area", "matter_type" ] )
 *         Types whose entries never say anything about a particular matter.
 *
 *     registerMatterTypes( [ "task", "invoice" ] )
 *         Types whose every snapshot names the one matter it belongs to, as
 *         `matterId`. "matter" itself is named by its own id. Not a type whose
 *         own screen hides part of the record by who is looking (a deadline's
 *         proceeding, a closure's counts): the copy here hides nothing.
 *
 *     registerHidden( ( firmId, userId ) => [ { id, words : [ "MAT-000012" ] } ] )
 *         The matters this person may not see, and text that would give one
 *         away inside another record's entry.
 *
 * Someone with nothing hidden from them reads everything. For anyone else, a
 * type nobody registered is withheld: a new kind of record must not leak past
 * a wall because its module forgot this file.
 */
component singleton {

	variables.open        = {};
	variables.matterTypes = {};
	variables.hidden      = [];

	function registerOpen( required array types ){
		for ( var type in arguments.types ) {
			variables.open[ type ] = true;
		}

		return this;
	}

	function registerMatterTypes( required array types ){
		for ( var type in arguments.types ) {
			variables.matterTypes[ type ] = true;
		}

		return this;
	}

	function registerHidden( required any source ){
		variables.hidden.append( arguments.source );

		return this;
	}

	/**
	 * @return `{ walled, open, matterTypes, hiddenIds, hiddenWords }`; only
	 *         `walled` matters when it is false
	 */
	struct function scopeFor( required numeric firmId, required numeric userId ){
		var ids   = [];
		var words = [];

		for ( var source in variables.hidden ) {
			for ( var matter in source( arguments.firmId, arguments.userId ) ) {
				ids.append( matter.id );
				words.append( matter.words, true );
			}
		}

		return {
			"walled"      : !ids.isEmpty(),
			"open"        : variables.open.keyArray(),
			"matterTypes" : variables.matterTypes.keyArray(),
			"hiddenIds"   : ids,
			"hiddenWords" : words
		};
	}

}
