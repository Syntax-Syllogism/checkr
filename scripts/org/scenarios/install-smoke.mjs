import gate from "./gate-block-pass.mjs";
import { cleanup, noOp } from "../lib/fixtures.mjs";

// Package-only install: this scenario supplies its own deploy step, so the
// harness skips its source deploy and nothing from sfdx-source/checkr is
// deployed to the org. Only the reference Account trigger shim comes from
// source, as a subscriber's own shim would.
export default {
  name: "install-smoke",
  description:
    "Resets any installed checkr in a scratch org, installs --package, checks packaged metadata, deploys the reference shim, and proves a gate block and pass.",
  requires: { package: true, scratch: true, exclusive: true },
  identities: gate.identities,
  async deploy(ctx) {
    await ctx.deployPackage(ctx.packageId);
  },
  setup(ctx) {
    ctx.metric("priorUninstall", ctx.state.installReset.uninstalled);
    ctx.metric(
      "deactivatedEvidenceUsers",
      ctx.state.installReset.deactivatedUsers
    );
    ctx.lib.checkInstalled(
      ctx,
      "package version installed",
      ctx.packageId,
      "scenario/installed.json"
    );
    const metadata = ctx.packageMetadata();
    ctx.artifact("scenario/package-metadata.json", metadata);
    ctx.checkPackageMetadata(metadata);
    ctx.deployReferenceShim();
    ctx.check("reference trigger shim deployed post-install", true);
    gate.setup(ctx);
  },
  run(ctx) {
    gate.run(ctx);
  },
  verify: noOp,
  cleanup
};
