export default {
  project: "checkr",
  evidenceCli: "0.4.0",
  orgDefault: "require-choice",
  protectedOrgs: {
    aliases: ["checkr-evidence"],
    env: "CKR_EVIDENCE_ORG"
  },
  deploySource: ["sfdx-source/checkr", "sfdx-source/reference"],
  adminPermissionSet: "CKR_Admin",
  deactivateCreatedIdentities: true,
  release: { requiredScenarios: ["install-smoke", "install-upgrade"] },
  frontMatter: true,
  hooks: { context: "./scripts/org/lib/context.mjs" }
};
