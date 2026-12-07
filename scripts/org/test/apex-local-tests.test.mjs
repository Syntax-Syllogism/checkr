import test from "node:test";
import assert from "node:assert/strict";
import localTests, {
  coverageSummary,
  packageCoverage,
  packageApexNames
} from "../scenarios/apex-local-tests.mjs";
import { fakeLib } from "./fake-lib.mjs";

test("coverage computes class and overall percentages and rejects missing coverage", () => {
  const coverage = {
    coverage: [{ name: "Example", totalLines: 20, totalUncovered: 4 }]
  };
  assert.equal(coverageSummary({ coverage }).overall, 80);
  assert.equal(
    coverageSummary({ coverage, summary: { orgWideCoverage: "76%" } }).overall,
    76
  );
  assert.equal(coverageSummary({}).overall, null);
  const reported = coverageSummary({
    coverage: {
      coverage: [{ name: "Example", totalLines: 20, totalCovered: 17 }]
    }
  });
  assert.equal(reported.classes[0].coveredLines, 17);
  assert.equal(reported.overall, 85);
  assert.equal(
    coverageSummary({
      coverage: { coverage: [{ name: "Example", totalLines: 20 }] }
    }).classes[0].percent,
    null
  );
});

test("package coverage counts only Apex under sfdx-source/checkr", () => {
  const names = packageApexNames(process.cwd());
  assert.ok(names.has("CKR_AppFactory"));
  assert.ok(names.size > 10);
  assert.ok(!names.has("CheckrSmokeSeed"));
  assert.ok(!names.has("CKR_AccountTrigger"));
  const classes = [
    { name: "CKR_AppFactory", coveredLines: 9, totalLines: 10 },
    { name: "CheckrSmokeSeed", coveredLines: 0, totalLines: 90 }
  ];
  assert.equal(packageCoverage(classes, names), 90);
  assert.equal(packageCoverage([], names), null);
});

test("Apex evidence preserves a typed CLI failure payload", async () => {
  const error = new fakeLib.SfError("org command failed");
  error.payload = { message: error.message };
  const files = {};
  await assert.rejects(
    localTests.run({
      lib: fakeLib,
      runAer: () => ({ status: 0, tests: [] }),
      artifact: (name, value) => (files[name] = value),
      metric() {},
      check() {},
      sfJson: () => {
        throw error;
      }
    }),
    (failure) => failure === error
  );
  assert.equal(files["apex-results.json"], error.payload);
});
