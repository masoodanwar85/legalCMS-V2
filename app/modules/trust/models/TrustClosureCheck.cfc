/**
 * Money still in trust, for closing a matter. See ClosureCheckRegistry@matters.
 *
 * It asks for a reason and does not refuse: whether a matter may close with
 * money in trust is the firm's decision.
 */
component singleton {

	property name="ledgers"  inject="TrustLedgerRepository@trust";
	property name="requests" inject="TrustPaymentRepository@trust";
	property name="money"    inject="Money@billing";

	array function check( required numeric firmId, required numeric matterId ){
		var holding  = 0;
		var pending  = [];
		var balances = [];

		for ( var ledger in variables.ledgers.listForFirm( arguments.firmId, 0, 0, { "matter_id" : arguments.matterId } ) ) {
			var balance = variables.ledgers.balanceOf( arguments.firmId, ledger.id );

			balances.append( "#ledger.id#:#balance#" );

			if ( !variables.money.isZero( balance ) ) {
				holding++;
			}

			pending.append(
				variables.requests
					.listForFirm( arguments.firmId, 0, 0, { "ledger_id" : ledger.id, "status" : "pending" } )
					.map( ( r ) => r.id ),
				true
			);
		}

		return [
			{
				"key"    : "trust_money",
				"label"  : "Trust money",
				"result" : holding + pending.len() > 0 ? "attention" : "clear",
				"detail" : holding + pending.len() > 0
					? "Trust ledgers not at nil: #holding#. Payments waiting for a second person: #pending.len()#."
					: "No money in trust.",
				// Hashed: many ledgers would not fit, and it only has to change when one of these does.
				"state"  : hash( "#balances.toList()#|#pending.toList()#" )
			}
		];
	}

}
