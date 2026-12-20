/** What the two handlers that post to an estate's account share. */
component extends="billing.models.BillingHandler" {

	/** 201 with the entry, or 200 with the first one when the key was seen before. The service wrote the change log. */
	private function posted( event, required any work ){
		var outcome = {};

		try {
			outcome = arguments.work();
		} catch ( any e ) {
			return failFromException( arguments.event, e );
		}

		return respond( event = arguments.event, data = outcome.journal, statusCode = outcome.repeated ? 200 : 201 );
	}

}
