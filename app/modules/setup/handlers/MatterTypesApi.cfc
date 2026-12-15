/**
 * The firm's matter types. `GET ?practiceAreaId=` lists one area's. All the work is in SetupApiHandler.
 */
component extends="setup.models.SetupApiHandler" {

	variables.kind         = "matterType";
	variables.resourceType = "matter_type";
	variables.parentParam  = "practiceAreaId";

}
