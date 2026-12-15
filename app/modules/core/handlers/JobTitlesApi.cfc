/**
 * The firm's job titles. All the work is in StructureApiHandler.
 */
component extends="core.models.structure.StructureApiHandler" {

	variables.kind         = "jobTitle";
	variables.resourceType = "job_title";

	variables.permissions = {
		"index"  : "firm.view",
		"show"   : "firm.view",
		"create" : "firm.structure.manage",
		"update" : "firm.structure.manage",
		"remove" : "firm.structure.manage"
	};

}
