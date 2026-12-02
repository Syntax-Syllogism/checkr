import { mkdirSync, readFileSync, unlinkSync, writeFileSync } from "node:fs";
import { join } from "node:path";

export class OrgLockError extends Error {}

function readLock(path) {
  try {
    return readFileSync(path, "utf8");
  } catch (error) {
    if (error.code !== "ENOENT") throw error;
  }
}

function isDead(pid) {
  if (!Number.isInteger(pid) || pid <= 0) return false;
  try {
    process.kill(pid, 0);
    return false;
  } catch (error) {
    if (error.code === "ESRCH") return true;
    if (error.code === "EPERM") return false;
    throw error;
  }
}

function parseLock(contents) {
  try {
    return JSON.parse(contents) ?? {};
  } catch {
    return {};
  }
}

export function acquireOrgLock({ directory, orgId, org, scenarios, log }) {
  if (!/^00D[a-zA-Z0-9]{12}(?:[a-zA-Z0-9]{3})?$/.test(orgId))
    throw new Error("Cannot lock evidence run without a Salesforce org ID");
  mkdirSync(directory, { recursive: true, mode: 0o700 });
  const path = join(directory, `${orgId.slice(0, 15)}.lock`);
  const recoveryPath = `${path}.reclaim`;
  const contents = JSON.stringify({
    pid: process.pid,
    startedAt: new Date().toISOString(),
    scenarios,
    cwd: process.cwd()
  });
  for (;;) {
    try {
      writeFileSync(path, contents, { flag: "wx", mode: 0o600 });
      break;
    } catch (error) {
      if (error.code !== "EEXIST") throw error;
    }

    const previous = readLock(path);
    if (previous === undefined) continue;
    const owner = parseLock(previous);
    if (!isDead(owner.pid)) {
      const details =
        Number.isInteger(owner.pid) && owner.pid > 0
          ? ` (pid ${owner.pid}, started ${owner.startedAt}, scenarios ${owner.scenarios})`
          : "";
      throw new OrgLockError(
        `Another evidence run${details} is using org ${org}. Wait for it, or remove ${path} if it is stale.`
      );
    }

    // Serialize stale-lock removal so two contenders cannot unlink a new lock.
    try {
      writeFileSync(recoveryPath, "", { flag: "wx", mode: 0o600 });
    } catch (error) {
      if (error.code !== "EEXIST") throw error;
      throw new OrgLockError(
        `Evidence lock recovery is in progress for org ${org}. Wait for it, or remove ${recoveryPath} if it is stale.`
      );
    }
    try {
      if (readLock(path) === previous) {
        log(
          `Warning: taking over stale evidence lock for org ${org} (pid ${owner.pid}).`
        );
        unlinkSync(path);
      }
    } finally {
      unlinkSync(recoveryPath);
    }
  }

  const release = () => {
    process.off("SIGINT", interrupt);
    process.off("SIGTERM", terminate);
    if (readLock(path) === contents) unlinkSync(path);
  };
  const stop = (code) => {
    try {
      release();
    } finally {
      process.exit(code);
    }
  };
  const interrupt = () => stop(130);
  const terminate = () => stop(143);
  process.on("SIGINT", interrupt);
  process.on("SIGTERM", terminate);
  return release;
}
