# Integración MCP (`chopux-blood --mcp`)

`chopux-blood --mcp` expone un servidor **Model Context Protocol (MCP)** por **stdio** (JSON-RPC 2.0, una línea por mensaje, protocolo `2024-11-05`) sin abrir puertos ni sockets de red.

## Herramientas expuestas

| Tool | Modo | Descripción |
| :--- | :--- | :--- |
| `scan_skills` | Solo lectura | Escanea skills, reglas y subagentes (`ScanReport` schema v1). |
| `doctor` | Solo lectura | Diagnóstico integral (`DoctorReport` schema v1): duplicados, divergencias, enlaces rotos, metadatos inválidos, `invocation_mode`, permisos y skills compartidas. |
| `diff_snapshot` | Solo lectura | Compara el estado actual contra un snapshot JSON v1 previo. |
| `plan_sync` | Solo lectura | Simula `--dedupe`/`--sync` y devuelve un `SyncReport` con **`plan_id`** (SHA-256 canónico). |
| `apply_sync` | Escritura protegida | Aplica **exactamente** el plan revisado. Exige **`confirm: true`** y **`plan_id`** vigente; si cambió algún archivo tras `plan_sync`, aborta con `plan_stale` sin modificar nada. |

---

## Configuraciones listas para clientes MCP

### Claude Code (`~/.claude/mcp.json` o `.mcp.json` del proyecto)

```json
{
  "mcpServers": {
    "chopux-blood": {
      "command": "chopux-blood",
      "args": ["--mcp"]
    }
  }
}
```

### OpenAI Codex CLI (`~/.codex/config.toml`)

```toml
[mcp_servers.chopux-blood]
command = "chopux-blood"
args = ["--mcp"]
```

### OpenCode (`~/.config/opencode/opencode.json`)

```json
{
  "mcp": {
    "chopux-blood": {
      "type": "local",
      "command": ["chopux-blood", "--mcp"],
      "enabled": true
    }
  }
}
```

### Cursor / Windsurf (`mcp.json`)

```json
{
  "mcpServers": {
    "chopux-blood": {
      "command": "/usr/local/bin/chopux-blood",
      "args": ["--mcp"]
    }
  }
}
```

> Si instalaste con `packaging/install.sh`, usa la ruta completa `~/.local/bin/chopux-blood` si `~/.local/bin` no está en el `PATH` del cliente GUI.

---

## Flujo seguro JSON-RPC 2.0 (con vinculación `plan_id`)

### 1. Inicializar

```json
{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"demo","version":"1.0"}}}
{"jsonrpc":"2.0","method":"notifications/initialized"}
```

### 2. Diagnóstico de solo lectura (`doctor`)

```json
{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"doctor","arguments":{"auto":true,"local":false}}}
```

La respuesta devuelve `structuredContent` conforme a [`schema/doctor-report.v1.schema.json`](../schema/doctor-report.v1.schema.json), con `read_only: true`, `status` (`healthy` / `warn` / `critical`) y hallazgos accionables (`DR-DIV-001`, `DR-DUP-001`, `DR-LNK-001`, `DR-META-001`, `DR-INV-001`, `DR-CFG-*`, `DR-ACC-001`, `DR-SHR-001`).

### 3. Planificar (`plan_sync` — siempre dry-run)

```json
{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"plan_sync","arguments":{"mode":"dedupe","targets":"codex,antigravity"}}}
```

Guarda el campo `structuredContent.plan_id` (SHA-256 de 64 caracteres hexadecimales).

### 4. Aplicar el plan revisado (`apply_sync`)

```json
{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"apply_sync","arguments":{"mode":"dedupe","targets":"codex,antigravity","plan_id":"<PLAN_ID_DE_PLAN_SYNC>","confirm":true,"keep_backups":false}}}
```

### 5. Protección ante cambios posteriores (`plan_stale`)

Si se modifica, añade, borra o sustituye por symlink cualquier archivo involucrado entre `plan_sync` y `apply_sync`:

- `apply_sync` devuelve `isError: true`.
- `structuredContent.plan_valid` es `false` y `structuredContent.applied_count` es `0`.
- `structuredContent.issues` contiene `kind: "plan_stale"` con el nuevo `plan_id` para solicitar una nueva revisión.

### 6. Prueba rápida desde terminal (en directorio temporal)

```bash
TMPD="$(mktemp -d)"
mkdir -p "$TMPD/.agents/skills/demo" "$TMPD/.codex/skills/demo"
printf -- '---\nname: demo\n---\nhello\n' > "$TMPD/.agents/skills/demo/SKILL.md"
cp "$TMPD/.agents/skills/demo/SKILL.md" "$TMPD/.codex/skills/demo/SKILL.md"

printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05"}}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"doctor","arguments":{"auto":true,"local":false}}}' \
  '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"plan_sync","arguments":{"mode":"dedupe"}}}' \
  | HOME="$TMPD" chopux-blood --mcp

rm -rf "$TMPD"
```

---

## Notas de seguridad

- El servidor MCP nunca abre puertos TCP/UDP.
- Tamaño máximo por mensaje: **256 KiB** (`MCP_MAX_LINE`); los mensajes mayores se descartan por completo hasta el siguiente salto de línea y devuelven `-32600` sin afectar la siguiente petición válida.
- Bytes UTF-8 inválidos en stdin devuelven `-32700` sin tumbar el servidor.
- Notificaciones sin `id` no generan respuesta; peticiones con `"id": null` devuelven `-32600` conforme a JSON-RPC 2.0.
- `keep_backups`, `targets` y `max_files` forman parte del `plan_id`: cambia cualquiera de ellos solo volviendo a llamar `plan_sync`.
- Tanto `plan_sync` como `apply_sync` aceptan `max_files` (entero `>= 1`) y rechazan `targets` vacíos tras normalizar (p. ej. `","`).
- El journal de rollback de `apply_sync` vive en memoria: revierte ante errores de I/O durante la ejecución, pero **no** ante `SIGKILL` o corte de energía (los respaldos `.chopux-bak` diferidos quedan en disco y `doctor` los reporta como `DR-CFG-002`). Además, `std.sys.Fs` en Blood `0.0.25` no expone `RENAME_NOREPLACE`, por lo que existe una ventana TOCTOU residual entre `lstat` y `rename`.
