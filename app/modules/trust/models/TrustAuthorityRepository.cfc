/** Written authorities for withdrawals, each with what it has been used for. See TrustAuthorityService. */
component singleton extends="trust.models.TrustRepository" {

	property name="transactions" inject="TrustTransactionRepository@trust";
	property name="money"        inject="Money@billing";

	variables.TABLE    = "trust_authorities";
	variables.ORDER_BY = [ "given_on" ];
	variables.FIELDS   = [
		{ column : "ledger_id",          key : "ledgerId",        type : "id" },
		{ column : "basis",              key : "basis",           type : "string" },
		{ column : "invoice_id",         key : "invoiceId",       type : "id" },
		{ column : "bill_given_on",      key : "billGivenOn",     type : "date" },
		{ column : "document_id",        key : "documentId",      type : "id" },
		{ column : "given_by_name",      key : "givenByName",     type : "string" },
		{ column : "given_on",           key : "givenOn",         type : "date" },
		{ column : "effective_on",       key : "effectiveOn",     type : "date" },
		{ column : "amount_limit",       key : "amountLimit",     type : "money" },
		{ column : "payee_name",         key : "payeeName",       type : "string" },
		{ column : "description",        key : "description",     type : "string" },
		{ column : "status",             key : "status",          type : "string" },
		{ column : "revoked_at",         key : "revokedAt",       type : "datetime" },
		{ column : "revoked_reason",     key : "revokedReason",   type : "string" },
		{ column : "created_by_user_id", key : "createdByUserId", type : "id" },
		{ column : "created_by_name",    key : "createdByName",   type : "string" }
	];

	array function forLedger( required numeric firmId, required numeric ledgerId ){
		var found = [];

		for ( var record in listForFirm( arguments.firmId, 0, 0, { "ledger_id" : arguments.ledgerId } ) ) {
			found.append( withUse( arguments.firmId, record ) );
		}

		return found;
	}

	struct function findDetailed( required numeric firmId, required numeric id ){
		var found = findInFirm( arguments.firmId, arguments.id );

		return found.isEmpty() ? {} : withUse( arguments.firmId, found );
	}

	private struct function withUse( required numeric firmId, required struct record ){
		var used = variables.transactions.usedAgainst( arguments.firmId, arguments.record.id );

		arguments.record[ "used" ]      = used;
		arguments.record[ "remaining" ] = variables.money.subtract( arguments.record.amountLimit, used );

		return arguments.record;
	}

}
