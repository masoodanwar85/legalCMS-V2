/**
 * Everything that points at a contact or a client, so that merging two
 * contacts can move it all. A module that adds a foreign key to `contacts` or
 * `clients` registers it from its own `onLoad`:
 *
 *     wirebox
 *         .getInstance( "ContactMergeRegistry@clients" )
 *         .pointsAtContact( table = "matter_participants", column = "contact_id", onceIn = [ "matter_id", "role" ] )
 *         .pointsAtClient( table = "invoices", column = "bill_to_client_id", fixedWhen = "status <> 'draft'" );
 *
 *   onceIn     the other columns of a unique key: two rows that would collide
 *              once both say the same contact stop the merge
 *   apart      a column of the same row that must not end up naming the same
 *              contact (nobody represents themself)
 *   fixedWhen  SQL for rows that may never be changed, like an issued bill.
 *              They stop a merge that would have to move them
 *
 * `neverBoth( sql )` adds a rule across tables: a query that finds a row when
 * the contacts :oneId and :otherId, in the firm :firmId, cannot be one.
 *
 * Forgetting to register is caught: a merge refuses to delete a contact that
 * anything still points at (ContactMergeRepository.stillPointingAt), and
 * ContactMergeApiSpec compares this list with the database's foreign keys.
 */
component singleton {

	variables.links   = { "contact" : [], "client" : [] };
	variables.clashes = [];

	function pointsAtContact( required string table, required string column, array onceIn = [], string apart = "" ){
		return add( "contact", { "table" : arguments.table, "column" : arguments.column, "onceIn" : arguments.onceIn, "apart" : arguments.apart, "fixedWhen" : "" } );
	}

	function pointsAtClient( required string table, required string column, array onceIn = [], string fixedWhen = "" ){
		return add( "client", { "table" : arguments.table, "column" : arguments.column, "onceIn" : arguments.onceIn, "apart" : "", "fixedWhen" : arguments.fixedWhen } );
	}

	function neverBoth( required string sql ){
		if ( !variables.clashes.find( arguments.sql ) ) {
			variables.clashes.append( arguments.sql );
		}

		return this;
	}

	array function clashQueries(){
		return variables.clashes;
	}

	/** @type "contact" or "client" */
	array function linksTo( required string type ){
		return variables.links[ arguments.type ];
	}

	private function add( required string type, required struct link ){
		var list = variables.links[ arguments.type ];
		var name = arguments.link.table & "." & arguments.link.column;

		// A reinit runs every onLoad again.
		if ( !list.some( ( known ) => known.table & "." & known.column == name ) ) {
			list.append( arguments.link );
			variables.links[ arguments.type ] = list;
		}

		return this;
	}

}
