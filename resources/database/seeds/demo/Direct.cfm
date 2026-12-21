<cfscript>
// What the API cannot make. Included by DemoData.cfm.

// Invoice dates. An invoice is always issued today, so none could ever be overdue in a new demo.
// Only invoices this seed issued are touched, and only their two dates.
for ( invoice in INVOICES ) {
	key = "invoice.#invoice[ 1 ]#.dated";
	if ( invoice[ 4 ] && invoice[ 5 ] && !has( key ) ) {
		queryExecute(
			"UPDATE invoices SET issued_on = :issuedOn, due_on = :dueOn WHERE id = :id AND firm_id = :firmId",
			{
				issuedOn : { value : wd( -invoice[ 5 ] ), cfsqltype : "cf_sql_date" },
				dueOn    : { value : wd( invoice[ 6 ] - invoice[ 5 ] ), cfsqltype : "cf_sql_date" },
				id       : { value : idOf( "invoice." & invoice[ 1 ] ), cfsqltype : "cf_sql_bigint" },
				firmId   : { value : seed.firmId, cfsqltype : "cf_sql_bigint" }
			}
		);
		wb.getInstance( "ChangeLogService@core" ).record(
			firmId       = seed.firmId,
			action       = "update",
			resourceType = "invoice",
			resourceId   = idOf( "invoice." & invoice[ 1 ] ),
			after        = { "issuedOn" : wd( -invoice[ 5 ] ), "dueOn" : wd( invoice[ 6 ] - invoice[ 5 ] ), "reason" : "Demo data: dated in the past" }
		);
		note( key, 0 );
	}
}

// Reminder emails already "sent". The real sender is not used, so no email is made.
if ( !has( "deliveries" ) ) {
	deliveries = wb.getInstance( "NotificationDeliveryRepository@core" );
	for ( who in [ "daniel", "mei", "sofia" ] ) {
		sampleKey = "demo-sample-#TODAY#";
		deliveries.ensure( seed.firmId, idOf( "user." & who ), "email", sampleKey, "demo-sample" );
		deliveries.markSent( seed.firmId, structKeyArray( deliveries.claim( seed.firmId, idOf( "user." & who ), "email", [ sampleKey ] ) ) );
	}
	note( "deliveries", 0 );
}

// A person with two-step sign-in on. Nobody can sign in as them: the password and secret are thrown away and
// every recovery code is used up here. Turning it on needs a phone, so the service is called direct.
make( "user.twostep", "owner", "users", { "name" : "Toby Sampleton", "email" : "twostep@demo.localhost", "password" : createUUID() & createUUID(), "roleIds" : [ idOf( "role.reception" ) ] } );
if ( !has( "twostep.on" ) ) {
	if ( wb.getInstance( "SecretBox@core" ).isConfigured() ) {
		twoStep = wb.getInstance( "TwoStepService@core" );
		totp    = wb.getInstance( "TotpService@core" );
		person  = wb.getInstance( "UserService@core" ).getUserByEmailForFirm( "twostep@demo.localhost", seed.firmId );
		if ( !twoStep.isEnabled( person.getId() ) ) {
			secret = twoStep.beginSetup( person ).secret;
			for ( code in twoStep.confirmSetup( person, totp.codeAt( secret, totp.stepAt() ) ) ) {
				twoStep.checkRecoveryCode( person.getId(), code );
			}
		}
		twoStep.spendChallenge( twoStep.openChallenge( twoStep.issueChallenge( person.getId(), "two_step" ).challenge, "two_step" ).id );
		note( "twostep.on", 0 );
	} else {
		say( "Skipped the two-step sample: this server has no TWO_STEP_ENCRYPTION_KEY." );
	}
}

// A password reset that expired yesterday. Asking for a real one would write an email.
if ( !has( "reset.sample" ) ) {
	wb.getInstance( "PasswordResetRepository@core" ).create( idOf( "user.twostep" ), lCase( hash( createUUID(), "SHA-256" ) ), dateAdd( "d", -1, now() ) );
	note( "reset.sample", 0 );
}

// An AI provider that is off and has no real key or address.
if ( wb.getInstance( "AiKeyBox@ai" ).isConfigured() ) {
	make( "ai.sample", "principal", "ai-providers", { "kind" : "openai_compatible", "name" : "Sample provider (off)", "model" : "sample-model", "baseUrl" : "https://ai.invalid/v1", "isEnabled" : false, "apiKey" : "not-a-real-key-demo-only" } );
} else {
	say( "Skipped the AI provider sample: this server has no AI_KEY_ENCRYPTION_KEY." );
}

// Last, so the file holds everything above.
make( "export.sample", "owner", "firm-exports" );
</cfscript>
