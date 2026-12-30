// Checks that npm overrides still affect an installed package in each lockfile.
// Remove stale overrides instead of leaving pins that no longer protect anything.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import semver from "semver";

const root = new URL("../../", import.meta.url);
const readJson = (path) =>
  JSON.parse(readFileSync(new URL(path, root), "utf8"));

const projects = [
  {
    name: "root",
    manifestPath: "package.json",
    lockPath: "package-lock.json"
  },
  {
    name: "docs-site",
    manifestPath: "docs-site/package.json",
    lockPath: "docs-site/package-lock.json"
  }
];

const dependencyFields = [
  "dependencies",
  "devDependencies",
  "optionalDependencies",
  "peerDependencies"
];

function splitOverrideKey(key) {
  const separator = key.indexOf("@", 1);
  if (separator === -1) {
    return { name: key, selector: null };
  }
  return {
    name: key.slice(0, separator),
    selector: key.slice(separator + 1)
  };
}

function packageNameAt(path) {
  const marker = "node_modules/";
  const index = path.lastIndexOf(marker);
  return index === -1 ? null : path.slice(index + marker.length);
}

function dependencyRanges(lock, manifest, name) {
  const ranges = new Set();
  for (const field of dependencyFields) {
    const manifestRange = manifest[field]?.[name];
    if (typeof manifestRange === "string") ranges.add(manifestRange);
  }
  for (const entry of Object.values(lock.packages)) {
    for (const field of dependencyFields) {
      const range = entry[field]?.[name];
      if (typeof range === "string") ranges.add(range);
    }
  }
  return [...ranges];
}

for (const project of projects) {
  const manifest = readJson(project.manifestPath);
  const lock = readJson(project.lockPath);
  const overrides = manifest.overrides ?? {};

  test(`${project.name} overrides match an installed package`, () => {
    for (const [key, target] of Object.entries(overrides)) {
      assert.equal(
        typeof target,
        "string",
        `${project.manifestPath} override ${key} should use a string target`
      );
      const { name } = splitOverrideKey(key);
      const installed = Object.entries(lock.packages).filter(
        ([path, entry]) => packageNameAt(path) === name && entry.version
      );

      assert.ok(
        installed.length > 0,
        `${project.manifestPath} override ${key} does not match any installed package in ${project.lockPath}`
      );
      assert.ok(
        installed.some(([, entry]) =>
          semver.satisfies(entry.version, target, { includePrerelease: true })
        ),
        `${project.manifestPath} override ${key} target ${target} is not installed in ${project.lockPath}`
      );
    }
  });

  test(`${project.name} version-scoped overrides match an installed dependency request`, () => {
    for (const [key, target] of Object.entries(overrides)) {
      const { name, selector } = splitOverrideKey(key);
      if (selector === null) continue;
      assert.ok(
        semver.validRange(selector, { includePrerelease: true }),
        `${project.manifestPath} override ${key} has an invalid version selector`
      );

      const matchingRanges = dependencyRanges(lock, manifest, name).filter(
        (range) =>
          semver.validRange(range, { includePrerelease: true }) &&
          semver.intersects(selector, range, { includePrerelease: true })
      );
      assert.ok(
        matchingRanges.length > 0,
        `${project.manifestPath} override ${key} -> ${target} no longer matches any installed request for ${name}; remove or update it`
      );
    }
  });
}
