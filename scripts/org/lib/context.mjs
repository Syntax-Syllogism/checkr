import config from "../../../evidence.config.mjs";
import { runAer } from "./aer.mjs";
import {
  CHECKR_PACKAGE,
  PERMISSION_SETS,
  checkPackageMetadata,
  deployReferenceShim,
  fixtureSnapshot,
  packageMetadata,
  removeReferenceShim,
  workerSave
} from "./package-metadata.mjs";

const requiredLib = [
  "SfError",
  "checkInstalled",
  "installPackage",
  "resetInstallOrg",
  "soqlLiteral"
];

export default function checkrContext(
  ctx,
  { config: hookConfig = config, cliVersion } = {}
) {
  const expected = hookConfig.evidenceCli;
  if (!expected) {
    throw new Error(
      "evidence.config.mjs must pin evidenceCli to an exact version"
    );
  }
  if (cliVersion !== expected) {
    throw new Error(
      `Evidence CLI ${expected} is required, found ${cliVersion ?? "an older version"}`
    );
  }
  for (const name of requiredLib) {
    if (typeof ctx.lib?.[name] !== "function") {
      throw new Error(`ctx.lib.${name} is missing`);
    }
  }
  return {
    runAer: () => runAer(ctx.root),
    async deployPackage(packageId) {
      ctx.state.installReset = await ctx.lib.resetInstallOrg(ctx, {
        packageName: CHECKR_PACKAGE,
        permissionSets: PERMISSION_SETS,
        removeSubscriberMetadata: removeReferenceShim
      });
      await ctx.lib.installPackage(ctx.sfJson, packageId, ctx.securityType);
    },
    checkPackageMetadata: (metadata) => checkPackageMetadata(ctx, metadata),
    deployReferenceShim: () => deployReferenceShim(ctx),
    fixtureSnapshot: () => fixtureSnapshot(ctx),
    packageMetadata: () => packageMetadata(ctx),
    workerSave: (accountId, rating) => workerSave(ctx, accountId, rating)
  };
}
