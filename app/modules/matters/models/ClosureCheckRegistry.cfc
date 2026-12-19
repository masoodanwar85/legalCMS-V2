/**
 * The closing checks other modules bring.
 *
 * Tasks, deadlines, money and trust live in modules that depend on this one,
 * so this one cannot ask them. Each registers a checker in its `onLoad`:
 *
 *     wirebox.getInstance( "ClosureCheckRegistry@matters" ).register( "TaskClosureCheck@workflow" );
 *
 * A checker has `check( firmId, matterId )`, which returns an array of
 *
 *     { key, label, result, detail, state?, matterIds? }
 *
 *   key     names the check for good ("trust_money")
 *   result  clear      nothing to do
 *           attention  something is still open; closing needs a note saying why that is all right
 *           confirm    the system cannot know; closing needs a note from a person
 *   detail  what was found, in words. Counts, never amounts or names: people
 *           without the money permissions read it too
 *   state   anything that changes when the finding does: the ids of what is
 *           open, a balance. At most 255 characters, so hash a list. Never
 *           shown. A changed state throws away the note made about the old one.
 *   matterIds  other matters the finding counts. Someone later walled out of
 *           one of them is shown nothingFound() instead.
 *
 * The walls on this matter are checked before any checker runs. A checker
 * that looks at *another* matter must leave out any with a wall
 * (`MatterRepository.unwalledIds()`), or its count would give it away, and
 * must say nothingFound() when it is clear, so nobody is told there is none.
 */
component singleton {

	property name="wirebox" inject="wirebox";

	function init(){
		variables.checkers = [ "MatterClosureCheck@matters" ];
		return this;
	}

	/** @mapping The checker's WireBox id. Registering it twice changes nothing. */
	function register( required string mapping ){
		if ( !variables.checkers.find( arguments.mapping ) ) {
			variables.checkers.append( arguments.mapping );
		}

		return this;
	}

	/** What a check that looks at other matters says when it is clear. Never varies, so it gives nothing away. */
	string function nothingFound(){
		return "None found open. Matters with restricted access are not counted.";
	}

	/** Every check for a matter. A checker that fails stops the closing: an unknown is never read as clear. */
	array function run( required numeric firmId, required numeric matterId ){
		var found = [];

		for ( var mapping in variables.checkers ) {
			found.append( variables.wirebox.getInstance( mapping ).check( arguments.firmId, arguments.matterId ), true );
		}

		return found;
	}

}
