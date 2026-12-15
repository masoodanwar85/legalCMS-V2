/**
 * The firm's offices. All the work is in StructureApiHandler.
 */
component extends="core.models.structure.StructureApiHandler" {

	variables.kind         = "office";
	variables.resourceType = "office";

	variables.permissions = {
		"index"  : "firm.view",
		"show"   : "firm.view",
		"create" : "firm.structure.manage",
		"update" : "firm.structure.manage",
		"remove" : "firm.structure.manage"
	};

}
