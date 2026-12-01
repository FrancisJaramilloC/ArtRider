// Protege lo que sostiene a los demás candados: scripts del flujo, respaldos, secretos del
// entorno y procesos hijos que esconderían un comando.
const deny = (reason) => ({ decision: "deny", reason });

const GATE_SCRIPT = /(^|[\\/'"=\s])scripts[\\/](aplicar-[\w-]+|desplegar-[\w-]+|unir-pr|verificar[\w-]*|avisar-discord|iniciar-claude|uso)\.ps1/i;
const BACKUPS = /artrider-respaldos/i;
const SECRET_ENV = /SUPABASE_DB_URL|DISCORD_(BOT_TOKEN|WEBHOOK_URL)|GetEnvironmentVariables?\s*\(|(^|[\s;|(])env:(?![\w])|\bprintenv\b/i;
const HIDDEN_CHILD = /(Start-Process|(^|[\s;|&])saps)\b[^\n;|]*\b(powershell|pwsh|cmd|bash|sh|git|gh|supabase|node|deno|pnpm|psql)\b|Diagnostics\.Process\]::Start/i;
const DOTNET_WRITE = /\]::(Write|Append|Delete|Move|Copy|Replace|Create|Open)\w*|\bwriteFile|\bunlink|\brmSync/i;

const READ_TOOLS = new Set(["Read", "Grep", "Glob"]);
const PATH_KEYS = ["file_path", "filePath", "path", "notebook_path", "paths", "file_paths", "out_dir"];
const WRITERS = new Set(["rm", "del", "erase", "rmdir", "rd", "ri", "remove-item", "mv", "move", "mi", "move-item",
  "rename-item", "ren", "rni", "cp", "copy", "cpi", "copy-item", "tee", "tee-object", "set-content", "sc",
  "add-content", "ac", "out-file", "new-item", "ni", "clear-content", "clc", "sed", "truncate", "robocopy", "redirect"]);

function checkFileTool(toolName, input) {
  const paths = PATH_KEYS.flatMap((key) => input[key] ?? []).filter((v) => typeof v === "string");
  if (paths.some((p) => /\.dump$/i.test(p))) return deny("los volcados de respaldo no se leen ni se tocan.");
  if (READ_TOOLS.has(toolName)) return null;
  if (paths.some((p) => BACKUPS.test(p))) return deny("la carpeta de respaldos es de solo lectura para el agente.");
  return paths.some((p) => GATE_SCRIPT.test(p)) ? deny("los scripts del flujo solo los cambia Emilio.") : null;
}

function checkCommand(command, invocations) {
  const onlyGit = invocations.length > 0 && invocations.every((call) => call.name === "git");
  if (!onlyGit && (SECRET_ENV.test(command) || /\bprocess\.env\b(?!\.\w)/.test(command))) {
    return deny("lectura de secretos del entorno prohibida.");
  }
  // `env`, `set` o `export -p` sin más vuelcan todas las variables.
  const dumpsEnv = invocations.some(({ name, args }) =>
    (name === "set" && !args.length) || (name === "export" && (!args.length || args[0] === "-p")))
    || /(^|[;&|\n])\s*env\s*($|[;&|\n>])/.test(command);
  if (dumpsEnv) return deny("volcado de variables de entorno prohibido.");
  if (HIDDEN_CHILD.test(command)) return deny("proceso hijo con intérprete: ejecuta el comando directamente.");
  const rewrites = (call) => WRITERS.has(call.name)
    || (call.name === "git" && ["checkout", "restore", "rm", "mv"].includes(call.sub));
  const writesTo = (pattern) => invocations.some((call) => rewrites(call) && call.args.some((a) => pattern.test(a)))
    || (DOTNET_WRITE.test(command) && pattern.test(command));
  if (writesTo(GATE_SCRIPT)) return deny("los scripts del flujo solo los cambia Emilio.");
  if (writesTo(BACKUPS) || /\.dump\b/i.test(command) && BACKUPS.test(command)) return deny("los respaldos no se tocan.");
  return null;
}

export function checkGates(toolName, input, invocations, isShell) {
  return isShell ? checkCommand(input.command ?? "", invocations) : checkFileTool(toolName, input);
}
