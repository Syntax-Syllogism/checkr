import assert from "node:assert/strict";
import path from "node:path";
import test from "node:test";
import { remarkRepoFileLinks } from "./remark-repo-file-links.mjs";

test("relative evidence links use public GitHub URLs and preserve fragments", () => {
  const docsRoot = path.resolve("docs");
  const transform = remarkRepoFileLinks({
    docsRoot,
    publicRepo: "Syntax-Syllogism/checkr"
  });
  const urls = [
    "../evidence/2026-10-20-operational-reporting-7ce1408/README.md",
    "../evidence/README.md#releases",
    "../evidence/releases/0.1.5.1/version.json",
    "../packaging.md#promote-a-version"
  ];
  const children = urls.map((url) => ({ type: "link", url }));
  transform(
    { children },
    { path: path.join(docsRoot, "admin-guide", "10-reports.md") }
  );
  const github =
    "https://github.com/Syntax-Syllogism/checkr/blob/release/docs/";
  assert.deepEqual(
    children.map(({ url }) => url),
    [
      github + "evidence/2026-10-20-operational-reporting-7ce1408/README.md",
      github + "evidence/README.md#releases",
      github + "evidence/releases/0.1.5.1/version.json",
      urls[3]
    ]
  );
});
