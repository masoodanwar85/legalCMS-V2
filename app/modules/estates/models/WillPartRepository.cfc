/** The lists a will is made of (appointments, gifts, residue): saved whole, with the will. See WillService. */
component extends="billing.models.BillingRepository" {

	/** Make these the only rows of the will, in this order. Call inside a `transaction`. */
	function replaceAll( required numeric firmId, required numeric willId, required array rows ){
		variables.query
			.from( variables.TABLE )
			.where( "firm_id", arguments.firmId )
			.where( "will_id", arguments.willId )
			.delete();

		for ( var i = 1; i <= arguments.rows.len(); i++ ) {
			var data = duplicate( arguments.rows[ i ] );

			data[ "willId" ]    = arguments.willId;
			data[ "sortOrder" ] = i;
			this.insert( arguments.firmId, data );
		}
	}

}
