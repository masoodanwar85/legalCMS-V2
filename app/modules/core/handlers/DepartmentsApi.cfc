/**
 * The firm's departments. All the work is in StructureApiHandler.
 */
component extends="core.models.structure.StructureApiHandler" {

	variables.kind         = "department";
	variables.resourceType = "department";

	variables.permissions = {
		"index"  : "firm.view",
		"show"   : "firm.view",
		"create" : "firm.structure.manage",
		"update" : "firm.structure.manage",
		"remove" : "firm.structure.manage"
	};

}
