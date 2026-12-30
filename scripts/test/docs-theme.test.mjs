import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const root = new URL("../../", import.meta.url);
const read = (path) => readFileSync(new URL(path, root), "utf8");

test("docs dependencies can be installed from the public npm registry", () => {
  const manifest = JSON.parse(read("docs-site/package.json"));
  const lock = JSON.parse(read("docs-site/package-lock.json"));
  const theme = "@syntax-syllogism/docs-theme";

  assert.equal(
    lock.packages[""].dependencies[theme],
    manifest.dependencies[theme]
  );
  for (const [name, entry] of Object.entries(lock.packages)) {
    if (entry.resolved) {
      assert.equal(
        new URL(entry.resolved).origin,
        "https://registry.npmjs.org",
        name
      );
    }
  }
  assert.ok(lock.packages[`node_modules/${theme}`].resolved);
});

test("docs publishing passes only its site deployment secret", () => {
  const workflow = read(".github/workflows/docs.yml");

  assert.match(workflow, /docs-publish\.yml@[0-9a-f]{40}\b/);
  assert.match(
    workflow,
    / {4}secrets:\n {6}SITE_PAGES_TOKEN: \$\{\{ secrets\.SITE_PAGES_TOKEN \}\}\s*$/
  );
});
