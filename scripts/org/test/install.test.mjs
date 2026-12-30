import test from "node:test";
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import config from "../../../evidence.config.mjs";
import checkrContext from "../lib/context.mjs";
import {
  LWC_BUNDLES,
  PERMISSION_SETS,
  removeReferenceShim
} from "../lib/package-metadata.mjs";
import { fakeLib } from "./fake-lib.mjs";
import smoke from "../scenarios/install-smoke.mjs";
import upgrade from "../scenarios/install-upgrade.mjs";

const OLD = "04t000000000001AAA";
const NEW = "04t000000000002AAA";

// A fake org: records every sf call and answers the queries the scenarios run.
function fakeOrg({
  installed = OLD,
  permissionSets = PERMISSION_SETS,
  shim = false
} = {}) {
  const ctx = {
    org: "scratch",
    state: {},
    securityType: "AllUsers",
    root: fileURLToPath(new URL("../../..", import.meta.url)),
    users: new Map([["worker", "worker@example.test"]]),
    worker: "worker@example.test",
    fixtureKey: "fixture",
    packageId: NEW,
    upgradeFrom: OLD,
    calls: [],
    anonymous: [],
    checks: [],
    metrics: {},
    artifacts: {},
    installed,
    version: null,
    packageVersion(version) {
      this.version = version;
    },
    check(name, passed, detail) {
      this.checks.push({ name, passed, detail });
    },
    metric(name, value) {
      this.metrics[name] = value;
    },
    artifact(name, value) {
      this.artifacts[name] = value;
    },
    soql(query) {
      if (query.includes("FROM PermissionSet "))
        return permissionSets.map((Name) => ({ Name }));
      if (query.includes("CKR_SupportedObject__mdt"))
        return [{ DeveloperName: "Account" }];
      if (query.includes("SELECT Rating")) return [{ Rating: "Hot" }];
      if (query.includes("FROM CKR_")) return [{ Id: "a00" }];
      return [{ Id: "001000000000001AAA" }];
    },
    runAnonymous(source) {
      this.anonymous.push(source);
      if (/updateChecklistItem/.test(source)) this.complete = true;
    },
    sfJson(args) {
      ctx.calls.push(args);
      const command = args.slice(0, 3).join(" ");
      if (command === "org display")
        return { result: { username: "admin@example.test" } };
      if (args[1] === "query") {
        const query = args[args.indexOf("--query") + 1];
        if (query.includes("FROM ApexTrigger"))
          return { result: { records: shim ? [{ Id: "trigger" }] : [] } };
      }
      if (args.includes("--use-tooling-api"))
        return {
          result: {
            records: LWC_BUNDLES.map((DeveloperName) => ({ DeveloperName }))
          }
        };
      if (command === "data update record") {
        const rating = args[args.indexOf("--values") + 1];
        const record = args[args.indexOf("--record-id") + 1];
        if (rating === "Rating=Hot" && (!ctx.complete || record === "fresh"))
          throw new Error(`${ctx.fixtureKey} requires completion`);
        return { result: {} };
      }
      return { result: {} };
    }
  };

  ctx.lib = {
    ...fakeLib,
    async resetInstallOrg(target, options) {
      assert.equal(target, ctx);
      assert.equal(options.packageName, "checkr");
      assert.deepEqual(options.permissionSets, PERMISSION_SETS);
      assert.equal(options.removeSubscriberMetadata, removeReferenceShim);
      const uninstalled = ctx.installed ? { packageId: ctx.installed } : null;
      if (uninstalled) await options.removeSubscriberMetadata(ctx);
      ctx.installed = null;
      return { uninstalled, deactivatedUsers: 2 };
    },
    async installPackage(sfJson, packageId, securityType) {
      assert.equal(sfJson, ctx.sfJson);
      ctx.installed = packageId;
      return ctx.sfJson([
        "package",
        "install",
        "--package",
        packageId,
        "--security-type",
        securityType
      ]);
    },
    checkInstalled(target, name, expected, artifact) {
      assert.equal(target, ctx);
      const installed = {
        packageId: ctx.installed,
        version: ctx.installed === OLD ? "0.1.0.1" : "0.1.0.2"
      };
      ctx.check(name, expected === installed.packageId);
      ctx.artifact(artifact, installed);
      return installed;
    }
  };
  return Object.assign(
    ctx,
    checkrContext(ctx, { config, cliVersion: config.evidenceCli })
  );
}

test("install-smoke installs only the package, checks metadata, deploys the shim, then proves the gate", async () => {
  const ctx = fakeOrg({ installed: null });
  await smoke.deploy(ctx);
  assert.equal(ctx.installed, NEW);
  assert.deepEqual(ctx.calls[0], [
    "package",
    "install",
    "--package",
    NEW,
    "--security-type",
    "AllUsers"
  ]);
  assert.ok(!ctx.calls.some((args) => args.includes("sfdx-source/checkr")));
  smoke.setup(ctx);
  const deploy = ctx.calls.find((args) => args[1] === "deploy");
  assert.equal(
    deploy[deploy.indexOf("--source-dir") + 1],
    join(ctx.root, "sfdx-source/reference/main/triggers")
  );
  assert.equal(ctx.metrics.priorUninstall, null);
  assert.equal(ctx.artifacts["scenario/installed.json"].version, "0.1.0.2");
  assert.ok(ctx.anonymous.some((source) => source.includes("publish")));
  smoke.run(ctx);
  assert.ok(ctx.checks.length >= 6);
  assert.deepEqual(
    ctx.checks.filter((check) => !check.passed),
    []
  );
});

test("missing packaged metadata fails the smoke checks", () => {
  const ctx = fakeOrg();
  ctx.checkPackageMetadata({
    permissionSets: ["CKR_Admin"],
    lwc: [],
    supportedObjects: []
  });
  assert.equal(ctx.checks.filter((check) => !check.passed).length, 3);
  assert.match(ctx.checks[0].detail, /CKR_User/);
});

test("install-upgrade upgrades in place, keeps checklist data, and still gates", async () => {
  const ctx = fakeOrg({ installed: null });
  await upgrade.deploy(ctx);
  assert.equal(ctx.installed, OLD);
  upgrade.setup(ctx);
  assert.equal(ctx.artifacts["scenario/installed-before.json"].packageId, OLD);
  // The record created after the upgrade has no instance and must be blocked.
  const soql = ctx.soql.bind(ctx);
  ctx.soql = (query) =>
    query.includes("-1'") ? [{ Id: "fresh" }] : soql(query);
  await upgrade.run(ctx);
  upgrade.verify(ctx);
  assert.equal(ctx.installed, NEW);
  assert.equal(ctx.metrics.upgrade, "performed");
  assert.equal(ctx.version, "0.1.0.2");
  assert.deepEqual(
    ctx.calls
      .filter(([kind, command]) => kind === "package" && command === "install")
      .map((args) => args.slice(-2)),
    [
      ["--security-type", "AllUsers"],
      ["--security-type", "AllUsers"]
    ]
  );
  assert.ok(
    ctx.checks.some(
      (check) => check.name === "items from the first install survive"
    )
  );
  assert.deepEqual(
    ctx.checks.filter((check) => !check.passed),
    []
  );
});

test("install-upgrade fails when data changes or the gate stops blocking", async () => {
  const ctx = fakeOrg({ installed: null });
  await upgrade.deploy(ctx);
  upgrade.setup(ctx);
  let upgraded = false;
  const sfJson = ctx.sfJson;
  ctx.sfJson = (args) => {
    if (args[0] === "package" && args[1] === "install") upgraded = true;
    if (upgraded && args[0] === "data") return { result: {} };
    return sfJson(args);
  };
  const soql = ctx.soql.bind(ctx);
  ctx.soql = (query) =>
    upgraded && query.includes("CKR_ChecklistInstanceItem__c")
      ? []
      : soql(query);
  await upgrade.run(ctx);
  const failed = ctx.checks.filter((check) => !check.passed).map((c) => c.name);
  assert.ok(failed.includes("items from the first install survive"));
  assert.ok(
    failed.includes("gate still blocks an incomplete record after upgrade")
  );
});

test("config requires both exclusive install scenarios and protects the shared org", () => {
  assert.deepEqual(config.release.requiredScenarios, [
    smoke.name,
    upgrade.name
  ]);
  assert.equal(config.orgDefault, "require-choice");
  assert.deepEqual(config.protectedOrgs, {
    aliases: ["checkr-evidence"],
    env: "CKR_EVIDENCE_ORG"
  });
  for (const scenario of [smoke, upgrade]) {
    assert.deepEqual(scenario.requires, {
      package: true,
      scratch: true,
      exclusive: true
    });
  }
});

test("reset callback removes the subscriber shim before installing and reports the reset", async () => {
  const ctx = fakeOrg({ shim: true });
  const sfJson = ctx.sfJson;
  let directory;
  ctx.sfJson = (args) => {
    if (args.includes("--manifest")) {
      const manifest = args[args.indexOf("--manifest") + 1];
      const destructive = args[args.indexOf("--post-destructive-changes") + 1];
      directory = dirname(manifest);
      assert.equal(dirname(destructive), directory);
      const apiVersion = JSON.parse(
        readFileSync(join(ctx.root, "sfdx-project.json"), "utf8")
      ).sourceApiVersion;
      assert.ok(
        readFileSync(manifest, "utf8").includes(
          `<version>${apiVersion}</version>`
        )
      );
      assert.match(
        readFileSync(destructive, "utf8"),
        /<members>CKR_AccountTrigger<\/members>/
      );
      assert.ok(args.includes("--ignore-conflicts"));
    }
    return sfJson(args);
  };
  await smoke.deploy(ctx);
  assert.deepEqual(
    ctx.calls.map((args) => args.slice(0, 3).join(" ")),
    [
      "data query --use-tooling-api",
      "project deploy start",
      "package install --package"
    ]
  );
  assert.equal(existsSync(directory), false);
  smoke.setup(ctx);
  assert.deepEqual(ctx.metrics.priorUninstall, { packageId: OLD });
  assert.equal(ctx.metrics.deactivatedEvidenceUsers, 2);
});

test("reset callback skips deployment when the subscriber shim is absent", async () => {
  const ctx = fakeOrg();
  await smoke.deploy(ctx);
  assert.ok(!ctx.calls.some(([kind]) => kind === "project"));
});

test("context hook requires the pinned evidence CLI and its lib helpers", () => {
  const ctx = fakeOrg();
  const hook = { config, cliVersion: config.evidenceCli };
  assert.equal(typeof checkrContext(ctx, hook).deployPackage, "function");
  assert.throws(
    () => checkrContext(ctx, { ...hook, cliVersion: "0.2.2" }),
    /Evidence CLI 0\.4\.0 is required, found 0\.2\.2/
  );
  assert.throws(
    () => checkrContext(ctx, { config }),
    /Evidence CLI 0\.4\.0 is required, found an older version/
  );
  const missing = { ...ctx, lib: { ...ctx.lib } };
  delete missing.lib.resetInstallOrg;
  assert.throws(
    () => checkrContext(missing, hook),
    /ctx\.lib\.resetInstallOrg is missing/
  );
});
