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

export default function checkrContext(ctx) {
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
