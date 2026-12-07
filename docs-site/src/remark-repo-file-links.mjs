import path from "node:path";

/**
 * Point repository file and evidence links at GitHub. Leave Markdown links
 * to published docs for remarkRelativeMdLinks to map to site routes.
 */
export function remarkRepoFileLinks({
  docsRoot,
  publicRepo,
  branch = "release"
}) {
  const repoRoot = path.dirname(docsRoot);
  return (tree, file) => {
    const source = file.path ?? file.history?.[0];
    if (!source) return;
    walk(tree, (node) => {
      const url = node.url;
      if (!url || /^([a-z][a-z0-9+.-]*:|#|\/)/i.test(url)) return;
      const [target, hash = ""] = url.split("#");
      if (!target) return;
      const resolved = path.resolve(path.dirname(source), target);
      const repoPath = path
        .relative(repoRoot, resolved)
        .split(path.sep)
        .join("/");
      if (repoPath.startsWith("..")) return;
      const inDocs = !path.relative(docsRoot, resolved).startsWith("..");
      const inEvidence = repoPath.startsWith("docs/evidence/");
      if (inDocs && !inEvidence && resolved.endsWith(".md")) return;
      node.url = `https://github.com/${publicRepo}/blob/${branch}/${repoPath}${hash ? `#${hash}` : ""}`;
    });
  };
}

function walk(node, fn) {
  if (node.type === "link") fn(node);
  for (const child of node.children ?? []) walk(child, fn);
}
