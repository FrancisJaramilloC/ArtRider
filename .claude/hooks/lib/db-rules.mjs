// Reglas contra la base de datos de producción (CLI, clientes SQL, HTTP y MCP).
export const PROD_REF = "rgjsjesjvxcybprtmhrc";

const deny = (reason) => ({ decision: "deny", reason });

const REMOTE_HOST = new RegExp(`${PROD_REF}|\\.supabase\\.(co|com|in)`, "i");
const LOCAL_HOST = /(@|\/\/|host=|^)(localhost|127\.0\.0\.1|\[::1\])([:/\s]|$)/i;
const SQL_CLIENTS = new Set(["psql", "pg_dump", "pg_dumpall", "pg_restore", "pgcli"]);
const HTTP_CLIENTS = new Set(["curl", "wget", "irm", "iwr", "invoke-restmethod", "invoke-webrequest", "http"]);
/** Scripts del repo que leen .env y consultan producción. */
const PROD_SCRIPTS = /(^|[\\/])(check_db|check_items|check_packages|test_packages)\.(js|ts|mjs)$/;
const VALUE_FLAGS = new Set(["--workdir", "--profile", "-o", "--output", "--network-id", "--dns-resolver",
  "--project-ref", "--db-url", "-p", "--password", "--schema", "-s", "-f", "--file"]);

function checkSupabase(args) {
  const words = args.filter((a, i) => !a.startsWith("-") && !VALUE_FLAGS.has(args[i - 1]));
  const [group, action] = words;
  const urlAt = args.findIndex((a) => a === "--db-url" || a.startsWith("--db-url="));
  const url = urlAt === -1 ? null : args[urlAt].split("=").slice(1).join("=") || args[urlAt + 1] || "";
  const local = args.includes("--local") || (url !== null && LOCAL_HOST.test(url));
  const blocked = (what) => deny(`${what} apunta (o puede apuntar) a la base de producción.`);

  if (words.some((w) => w.includes("$"))) return deny("subcomando de supabase dinámico: escríbelo literalmente.");
  // Prohibidos siempre, también con --local: los ejecuta Emilio.
  const never = (group === "db" && ["push", "reset"].includes(action))
    || (group === "migration" && action === "repair")
    || (group === "functions" && ["deploy", "delete"].includes(action))
    || (group === "secrets" && ["set", "unset"].includes(action));
  if (never) {
    const via = group === "functions" ? " Usa scripts/desplegar-funcion.ps1." : " Para SQL usa scripts/aplicar-sql.ps1.";
    return deny(`supabase ${group} ${action} directo está prohibido.${via}`);
  }
  const dumping = group === "db" && action === "dump";
  if (url !== null && !local && !dumping) return blocked("supabase --db-url remoto");
  if (!dumping && args.some((a) => a === "--linked" || a.startsWith("--linked="))) return blocked("supabase --linked");
  // `db dump` queda permitido: solo lee y sirve para respaldar.
  if (group === "db" && ["pull", "remote"].includes(action) && !local) return blocked(`supabase db ${action}`);
  if (group === "migration" && ["list", "repair", "fetch", "squash"].includes(action) && !local) {
    return blocked(`supabase migration ${action}`);
  }
  if ((group === "inspect" || group === "storage") && !local) return blocked(`supabase ${group}`);
  if (group === "config" && action === "push") return blocked("supabase config push");
  return null;
}

/** Todo destino indicado debe ser local: una cadena de conexión manda sobre -h. */
function onlyLocal(args) {
  if (args.some((a) => a.includes("$") || a.includes("%"))) return false;
  const targets = args.flatMap((a, i) => {
    if (/^(-h|--host)$/.test(a)) return [`host=${args[i + 1] ?? ""}`];
    const joined = /^(?:-h|--host=)(.+)$/.exec(a);
    if (joined) return [`host=${joined[1]}`];
    return /postgres(ql)?:\/\/|(^|\s)(host|hostaddr|service)=/i.test(a) ? [a.replace(/^(-d|--dbname=)/, "")] : [];
  });
  const isLocal = (t) => LOCAL_HOST.test(t) && !/(host|hostaddr)=(?!localhost|127\.0\.0\.1|\[::1\])|service=|[?&]host/i.test(t);
  return targets.length > 0 && targets.every(isLocal);
}

export function checkDatabase({ name, args }) {
  if (name === "supabase") return checkSupabase(args);
  const text = args.join(" ");
  if (SQL_CLIENTS.has(name) && !onlyLocal(args)) {
    return deny(`${name} solo con destino local explícito y sin variables. Contra la base real usa scripts/aplicar-sql.ps1.`);
  }
  // Cobros y reembolsos reales: la API de producción de Kushki (UAT es api-uat.kushkipagos.com).
  if (HTTP_CLIENTS.has(name) && /\/\/api\.kushkipagos\.com/i.test(text)) {
    return deny("petición a Kushki producción: solo modo prueba (UAT).");
  }
  if (HTTP_CLIENTS.has(name) && new RegExp(PROD_REF, "i").test(text)) {
    return deny("petición HTTP al proyecto de producción.");
  }
  if (args.some((a) => /^postgres(ql)?:\/\//i.test(a) && REMOTE_HOST.test(a))) {
    return deny("cadena de conexión a una base remota de Supabase.");
  }
  if (["node", "tsx", "ts-node", "bun", "deno"].includes(name) && args.some((a) => PROD_SCRIPTS.test(a))) {
    return deny("este script consulta la base de producción.");
  }
  return null;
}

const MCP_SAFE = new Set(["search_docs", "get_project", "get_project_url", "get_publishable_keys",
  "list_projects", "list_organizations", "get_organization", "list_branches", "list_edge_functions",
  "get_edge_function", "authenticate", "complete_authentication"]);
const MCP_NEVER = new Set(["merge_branch", "reset_branch", "rebase_branch", "delete_branch",
  "pause_project", "restore_project", "run_notebook"]);

export function checkSupabaseMcp(toolName, input) {
  const operation = toolName.split("__").pop();
  if (MCP_SAFE.has(operation)) return null;
  if (MCP_NEVER.has(operation)) return deny(`${operation} (MCP Supabase) puede afectar a producción.`);
  const projectId = input.project_id ?? input.project_ref;
  if (!projectId || projectId === PROD_REF) {
    return deny(`${operation} (MCP Supabase) contra producción: usa scripts/aplicar-sql.ps1 o desplegar-funcion.ps1.`);
  }
  return null;
}
