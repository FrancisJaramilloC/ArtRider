// Órdenes destructivas, otros gestores de paquetes, despliegues y limpieza con git.
const deny = (reason) => ({ decision: "deny", reason });
const REMOVERS = new Set(["rm", "rmdir", "rd", "del", "erase", "ri", "remove-item"]);
const VERCEL_WRITES = new Set(["deploy", "env", "promote", "rollback", "remove", "rm", "domains", "dns", "alias", "link"]);

/** Borrado recursivo y forzado: rm -rf, rm -r -f, Remove-Item -Recurse -Force. */
function isForcedRecursive(args) {
  const flags = args.filter((a) => a.startsWith("-")).map((a) => a.toLowerCase());
  const cluster = flags.filter((f) => /^-[rfivd]+$/.test(f)).join("");
  const recursive = cluster.includes("r") || flags.some((f) => f.startsWith("-rec") || f === "--recursive");
  const forced = cluster.includes("f") || flags.some((f) => f.startsWith("-fo") || f === "--force");
  return recursive && forced;
}

export function checkTool({ name, args }) {
  if (name === "paquetes-prohibidos") return deny("solo pnpm: npm, npx y yarn están prohibidos.");
  if (REMOVERS.has(name) && isForcedRecursive(args)) return deny("borrado recursivo y forzado (rm -rf) prohibido.");
  if (name === "vercel") {
    const command = args.find((a) => !a.startsWith("-"));
    if (!command || VERCEL_WRITES.has(command)) return deny("vercel cambia el servicio real: lo ejecuta Emilio.");
  }
  return null;
}

export function checkCleanup({ sub, args }) {
  if (sub === "clean") {
    const dryRun = args.some((a) => a === "--dry-run" || /^-[A-Za-z]*n/.test(a));
    return dryRun ? null : deny("git clean borra archivos sin seguimiento.");
  }
  const forced = args.some((a) => /^-[A-Za-z]*f/.test(a) || (a.length > 3 && "--force".startsWith(a)));
  return sub === "worktree" && args[0] === "remove" && forced ? deny("git worktree remove --force descarta cambios.") : null;
}
