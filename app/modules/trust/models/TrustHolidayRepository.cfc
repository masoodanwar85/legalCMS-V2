/** The days a firm does not work, besides weekends. See WorkingDays. */
component singleton extends="trust.models.TrustRepository" {

	variables.TABLE    = "trust_holidays";
	variables.ORDER_BY = [ "holiday_on" ];
	variables.FIELDS   = [
		{ column : "holiday_on", key : "holidayOn", type : "date" },
		{ column : "name",       key : "name",      type : "string" }
	];

}
