/**
 * What a document template can take from a will: the `will.` merge fields
 * (registered with MergeFields@documents) and their values for one will.
 *
 * Left out on purpose: the background notes, which are instructions to the
 * firm and not the words of a will.
 */
component singleton {

	// role -> the text field listing everyone in it
	variables.NAMES = {
		"executor"            : "will.executorNames",
		"substitute_executor" : "will.substituteExecutorNames",
		"trustee"             : "will.trusteeNames",
		"guardian"            : "will.guardianNames",
		"substitute_guardian" : "will.substituteGuardianNames"
	};

	struct function catalogue(){
		return {
			"refusal" : "This template is filled from a will. Open the will and generate it there.",
			"text"    : {
				"will.name"                    : "The full name of the person making the will",
				"will.kind"                    : "will or codicil",
				"will.funeralWishes"           : "Funeral wishes",
				"will.otherWishes"             : "Other wishes",
				"will.executorNames"           : "The executors, e.g. A, B and C",
				"will.substituteExecutorNames" : "The substitute executors, the same way",
				"will.trusteeNames"            : "The trustees, the same way",
				"will.guardianNames"           : "The guardians, the same way",
				"will.substituteGuardianNames" : "The substitute guardians, the same way"
			},
			"flags" : {
				"will.draft"         : "The will has not been approved yet",
				"will.codicil"       : "It is a codicil",
				"will.manyExecutors" : "There is more than one executor",
				"will.manyTrustees"  : "There is more than one trustee",
				"will.manyGuardians" : "There is more than one guardian"
			},
			"lists" : {
				"will.appointments" : { "label" : "Everyone appointed", "items" : [ "position", "role", "name", "note" ] },
				"will.gifts"        : {
					"label" : "The gifts; amount is blank when none was entered",
					"items" : [ "position", "recipient", "kind", "description", "amount", "condition", "ifFails" ]
				},
				"will.residue" : {
					"label" : "Who shares what is left; share reads 1/3, or the whole",
					"items" : [ "position", "recipient", "share", "condition", "ifFails" ]
				}
			}
		};
	}

	/** @will as WillService.get() returns it */
	struct function valuesOf( required struct will ){
		var values = {
			"will.name"          : toString( arguments.will.testatorName ),
			"will.kind"          : toString( arguments.will.kind ),
			"will.funeralWishes" : toString( arguments.will.funeralWishes ),
			"will.otherWishes"   : toString( arguments.will.otherWishes ),
			"will.draft"         : arguments.will.status == "draft",
			"will.codicil"       : arguments.will.kind == "codicil",
			"will.appointments"  : [],
			"will.gifts"         : [],
			"will.residue"       : []
		};
		var people = {};

		for ( var role in variables.NAMES ) {
			people[ role ] = [];
		}

		for ( var person in arguments.will.appointments ) {
			values[ "will.appointments" ].append( {
				"position" : toString( values[ "will.appointments" ].len() + 1 ),
				"role"     : replace( person.role, "_", " ", "all" ),
				"name"     : toString( person.personName ),
				"note"     : toString( person.note )
			} );

			if ( structKeyExists( people, person.role ) ) {
				people[ person.role ].append( toString( person.personName ) );
			}
		}

		for ( var listed in variables.NAMES ) {
			values[ variables.NAMES[ listed ] ] = joined( people[ listed ] );
		}

		values[ "will.manyExecutors" ] = people.executor.len() > 1;
		values[ "will.manyTrustees" ]  = people.trustee.len() > 1;
		values[ "will.manyGuardians" ] = people.guardian.len() > 1;

		for ( var gift in arguments.will.gifts ) {
			values[ "will.gifts" ].append( {
				"position"    : toString( values[ "will.gifts" ].len() + 1 ),
				"recipient"   : toString( gift.recipientName ),
				"kind"        : toString( gift.kind ),
				"description" : toString( gift.description ),
				"amount"      : withCommas( gift.amount ),
				"condition"   : toString( gift.conditionText ),
				"ifFails"     : toString( gift.ifFails )
			} );
		}

		for ( var portion in arguments.will.residue ) {
			values[ "will.residue" ].append( {
				"position"  : toString( values[ "will.residue" ].len() + 1 ),
				"recipient" : toString( portion.recipientName ),
				"share"     : portion.shareNumerator == portion.shareDenominator ? "the whole" : "#portion.shareNumerator#/#portion.shareDenominator#",
				"condition" : toString( portion.conditionText ),
				"ifFails"   : toString( portion.ifFails )
			} );
		}

		return values;
	}

	/** A, B and C */
	private string function joined( required array names ){
		var size = arguments.names.len();

		if ( size < 2 ) {
			return size ? arguments.names[ 1 ] : "";
		}

		return arrayToList( arraySlice( arguments.names, 1, size - 1 ), ", " ) & " and " & arguments.names[ size ];
	}

	/** 5000.00 -> 5,000.00, by its digits so a large amount is never rounded. */
	private string function withCommas( required any amount ){
		return reReplace( toString( arguments.amount ), "(\d)(?=(\d{3})+(\.|$))", "\1,", "all" );
	}

}
