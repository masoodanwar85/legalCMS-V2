/**
 * The firm's matter subtypes. `GET ?matterTypeId=` lists one type's. All the work is in SetupApiHandler.
 */
component extends="setup.models.SetupApiHandler" {

	variables.kind         = "matterSubtype";
	variables.resourceType = "matter_subtype";
	variables.parentParam  = "matterTypeId";

}
