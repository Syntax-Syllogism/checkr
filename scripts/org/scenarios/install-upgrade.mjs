import gate from "./gate-block-pass.mjs";
import { cleanup } from "../lib/fixtures.mjs";

// Installs --upgrade-from, completes a gated checklist through it, upgrades in
// place to --package and checks that the checklist data survives and the gate
// still blocks and passes.
export default {
  name: "install-upgrade",
  description:
    "Resets any installed checkr in a scratch org, installs --upgrade-from, completes a gated checklist, upgrades to --package, and checks data and gate behavior survive.",
  requires: { package: true, scratch: true, exclusive: true },
  identities: gate.identities,
  async deploy(ctx) {
    await ctx.deployPackage(ctx.upgradeFrom);
  },
  setup(ctx) {
    ctx.metric("priorUninstall", ctx.state.installReset.uninstalled);
    ctx.metric(
      "deactivatedEvidenceUsers",
      ctx.state.installReset.deactivatedUsers
    );
    ctx.metric("upgradeFrom", ctx.upgradeFrom ?? null);
    ctx.lib.checkInstalled(
      ctx,
      "starting version installed",
      ctx.upgradeFrom,
      "scenario/installed-before.json"
    );
    ctx.deployReferenceShim();
    gate.setup(ctx);
  },
  async run(ctx) {
    // Block, complete the checklist, then pass: the seeded template, published
    // version, instance and completed item are what the upgrade must keep.
    gate.run(ctx);
    const seeded = ctx.fixtureSnapshot();
    const upgrade = await ctx.lib.installPackage(
      ctx.sfJson,
      ctx.packageId,
      ctx.securityType
    );
    const installed = ctx.lib.checkInstalled(
      ctx,
      "upgraded in place to the new version",
      ctx.packageId,
      "scenario/installed-after.json"
    );
    if (installed?.version) ctx.packageVersion(installed.version);
    ctx.artifact("scenario/upgrade.json", upgrade);
    ctx.metric("upgrade", "performed");
    const kept = ctx.fixtureSnapshot();
    ctx.artifact("scenario/data-before-after.json", { seeded, kept });
    for (const key of Object.keys(seeded))
      ctx.check(
        `${key} from the first install survive`,
        seeded[key].length > 0 &&
          JSON.stringify(seeded[key]) === JSON.stringify(kept[key]),
        `${seeded[key].length} before, ${kept[key].length} after`
      );

    // The completed checklist still satisfies the gate after the upgrade.
    const [account] = ctx.soql(
      `SELECT Id FROM Account WHERE Name=${ctx.lib.soqlLiteral(ctx.fixtureKey + "-0")}`
    );
    const reset = ctx.workerSave(account.Id, "Cold");
    const passed = !reset && !ctx.workerSave(account.Id, "Hot");
    ctx.check(
      "completed checklist still passes the gate after upgrade",
      passed
    );

    // A record without an instance is still blocked by the published version.
    const [worker] = ctx.soql(
      `SELECT Id FROM User WHERE Username=${ctx.lib.soqlLiteral(ctx.worker)}`
    );
    ctx.runAnonymous(
      `insert new Account(Name=${ctx.lib.soqlLiteral(ctx.fixtureKey + "-1")}, Rating='Cold', OwnerId=${ctx.lib.soqlLiteral(worker.Id)});`
    );
    const [fresh] = ctx.soql(
      `SELECT Id FROM Account WHERE Name=${ctx.lib.soqlLiteral(ctx.fixtureKey + "-1")}`
    );
    const error = ctx.workerSave(fresh.Id, "Hot");
    ctx.artifact("scenario/blocked-after-upgrade.json", { message: error });
    ctx.check(
      "gate still blocks an incomplete record after upgrade",
      Boolean(error?.includes(`${ctx.fixtureKey} requires completion`)),
      error ?? "save succeeded"
    );
  },
  verify(ctx) {
    ctx.check("upgrade performed", ctx.metrics.upgrade === "performed");
  },
  cleanup
};
