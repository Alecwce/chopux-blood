# chopux-blood

Auditor, sincronizador y TUI interactiva ultrarrápida de *skills*, reglas y subagentes de IA (`SKILL.md`, `.mdc`, `.md`, `agents/openai.yaml`) escrito desde cero en **Blood `0.0.25`**.

- **12 módulos propios** (`3 503` líneas en Blood puro, cero dependencias externas de runtime: `ldd` depende únicamente de `libc.so.6`).
- **~1.1 MB** stripped ELF frente a **76 MB** de un cliente de escritorio Tauri/WebKit.
- **52/52 pruebas** (`MemFs`, symlinks, YAML, SHA-256, caché, diff, TUI, dedupe/sync atómico, MCP) y **0 hallazgos en `blood lint`**.
- **Paridad JSON 100 % verificada** contra una implementación equivalente en Rust `1.100.1` (`std` puro).

Autor: **Alex II Lazo** (`@Alecwce`) · **Ryukami Labs** · Licencia **MIT**.

---

## Características principales (`v0.7.0`)

- **Autodescubrimiento multiagente (`--auto`)**: 8 familias globales (`global`, `claude-code`, `cursor`, `codex`, `windsurf`, `amp`, `antigravity`, `opencode`) + raíces locales (`skills`, `.skills`). Conserva `.system/` de Codex y filtra ruido documental (`README.md`, `CHANGELOG.md`, `AGENTS.md`, etc.).
- **Identidad física y symlinks**: canonicaliza rutas y usa `dev`/`inode` (`stat.file_id()`) para separar **instalaciones compartidas** (symlinks al mismo destino) de **conflictos reales**.
- **Parser YAML real y `.mdc`**: BOM UTF-8, CRLF, cierre obligatorio (`---`/`...`), claves raíz + `policy:`, multilínea `|`/`>`, escapes, comentarios `#`, `globs`, `alwaysApply`, `agents/openai.yaml` e `invocation_mode` (`user-invoked` / `model-invoked` + `invocation_mismatch`).
- **Detección de divergencias con SHA-256**: separa **`identical_copy`** (seguro de unificar con symlinks) de **`diverged`** (versiones desincronizadas, p. ej. rutas específicas por agente).
- **Deduplicación y sincronización segura (`--dedupe`, `--sync`)**: *dry-run* por defecto (exige `--apply`), verifica **la carpeta completa** por SHA-256 antes de tocar nada, nunca toca skills `diverged`, hace reemplazo atómico con backup/rollback y es 100 % idempotente.
- **TUI interactiva Andean Cyber-Loom 3.0 (`--tui`)**: portada animada con emblema geométrico, métricas del escaneo y barra «tejiendo skills…» (se reabre con `c`), 5 pestañas en chips (`Conflictos`, `Compartidas`, `Todas`, `Invocación`, `Issues`), búsqueda `/`, panel lateral con el plan real de sincronización dry-run (`s`), diff textual de skills divergentes, filtro por agente (`a`), ordenación por nombre/agente/estado (`o`), ayuda `?`, ancho Unicode correcto, redibujo al redimensionar y paleta TrueColor carmesí/oro/laguna/púrpura con restauración garantizada de terminal.
- **Lanzador de escritorio `.desktop`**: `packaging/chopux-blood.desktop`, icono SVG y wrapper `chopux-blood-launcher` abren `chopux-blood --tui --auto` en el emulador de terminal disponible; se instalan en `~/.local/share/applications` (o `/usr/share/applications` con el `.deb`).
- **Caché incremental rápida, snapshots, diff y gates CI**: `--cache FILE` reutiliza metadatos por inodo/tamaño/mtime y evita `resolve()`/`readlink` redundantes; solo reescribe la caché si hay cambios. Incluye `--save-snapshot FILE`, `--diff FILE`, `--fail-on-conflict`, `--fail-on-drift`, `--fail-on-diff` (`0` limpio, `1` gate activado, `2` error CLI).
- **Servidor MCP por stdio (`--mcp`)**: JSON-RPC 2.0 con tools `scan_skills`, `diff_snapshot`, `plan_sync` (dry-run) y `apply_sync` (exige `confirm=true`). Sin red ni dependencias; esquemas JSON v1 publicados en `schema/`.

---

## Instalación rápida (Linux `x86_64`)

### Opción 1 — Script portable (sin `sudo`, verifica SHA-256)

```bash
curl -fsSL https://raw.githubusercontent.com/Alecwce/chopux-blood/main/packaging/install.sh | bash
```

### Opción 2 — Paquete `.deb` (Ubuntu / Debian / Linux Mint)

Descarga `chopux-blood_0.7.0_amd64.deb` desde [Releases](https://github.com/Alecwce/chopux-blood/releases/latest) e instala:

```bash
sudo dpkg -i chopux-blood_0.7.0_amd64.deb
```

Solo declara `Depends: libc6 (>= 2.27)`. También instala la entrada «Chopux Blood» en el menú de aplicaciones con su icono.

### Lanzador de escritorio

Tras instalar con el script o el `.deb`, abre **Chopux Blood** desde el menú de aplicaciones o ejecuta:

```bash
chopux-blood-launcher
```

El wrapper detecta `chopux-blood` y abre `--tui --auto` en `x-terminal-emulator`, GNOME Terminal, Konsole, Kitty, Alacritty, Foot, Xfce Terminal, WezTerm, XTerm, ST u URXVT. Para instalar solo el binario sin `.desktop`, usa `CHOPUX_BLOOD_NO_DESKTOP=1`.

### Opción 3 — Compilar desde código (`blood 0.0.25` + Clang/LLD)

```bash
blood check && blood lint && blood test
blood build chopux_blood.main --release --opt 3 --lto thin -o target/chopux-blood
strip target/chopux-blood

# Empaquetar .deb + .tar.gz + SHA256SUMS.txt en dist/
./packaging/build-deb.sh
```

---

## Uso rápido

```bash
# Versión y ayuda
chopux-blood --version
chopux-blood --help

# Autodescubrimiento de todos los agentes instalados
chopux-blood --auto

# Interfaz interactiva en terminal (Andean Cyber-Loom)
chopux-blood --tui --auto

# Salida JSON versionada (schema_version: 1)
chopux-blood --auto --json

# Unificar carpetas 100% idénticas (dry-run primero, luego --apply)
chopux-blood --dedupe
chopux-blood --dedupe --apply

# Propagar skills no divergentes entre agentes vía symlinks
chopux-blood --sync --targets global,antigravity,opencode,codex
chopux-blood --sync --apply

# Servidor MCP por stdio (para Claude Code, Codex, OpenCode, etc.)
chopux-blood --mcp

# Snapshot, diff y gate para CI
chopux-blood --auto --save-snapshot baseline.json
chopux-blood --auto --diff baseline.json --fail-on-diff
chopux-blood --auto --fail-on-drift
```

Atajos TUI: `↑`/`↓` o `j`/`k` mover · `PgUp`/`PgDn`/`g`/`G` página e inicio/fin · `1–5`/`Tab`/`Shift-Tab` pestaña · `/` filtrar por nombre o ruta · `s` plan de sync dry-run · `a` ciclar agente · `o` ciclar orden (nombre/agente/estado) · `c` volver a la portada · `r` re-escanear · `?` ayuda · `q` o `Ctrl-C` salir. En la portada, cualquier tecla entra y `q` sale.

### Servidor MCP (`--mcp`)

`chopux-blood --mcp` habla JSON-RPC 2.0 por stdin/stdout (una línea por mensaje) sin abrir puertos ni sockets. Tools expuestas:

- `scan_skills` (`roots`, `auto`, `local`, `include_skills`) → `ScanReport` (solo lectura).
- `diff_snapshot` (`snapshot`, `roots`, `auto`, `local`) → `ScanReport` con `diff` (solo lectura).
- `plan_sync` (`mode: sync|dedupe`, `hub`, `targets`, `roots`) → `SyncReport` en dry-run (solo lectura).
- `apply_sync` (igual que `plan_sync` + `confirm: true`) → aplica el plan verificado por SHA-256.

Ejemplo de configuración para un cliente MCP:

```json
{
  "mcpServers": {
    "chopux-blood": { "command": "/ruta/a/chopux-blood", "args": ["--mcp"] }
  }
}
```

Los esquemas JSON v1 de `ScanReport`, `DiffReport` y `SyncReport` están en `schema/`.

---

## Optimización real con `blood profile --alloc`

Medido sobre `-- ~/.gemini/skills ~/.agents/skills` (eliminando el clonado completo en `metadata.blood`, las listas `Vec` por archivo en `scanner.blood` y pre-reservando `Bytes`):

| Métrica | `v0.3.0` | `v0.4.0` | Reducción |
| :--- | ---: | ---: | ---: |
| **Allocations** | `22.0K` | **`10.5K`** | **−52.3 %** |
| **Memoria asignada** | `8.3 MiB` | **`3.4 MiB`** | **−59.0 %** |
| **Wall time (mediana)** | `10.10 ms` | **`8.58 ms`** | **−15.0 %** |

---

## Benchmark honesto: Blood `0.0.25` vs Rust `1.100.1` (`std` puro)

Corpus sintético mixto de **600 archivos / 4 raíces / 563 entradas** (skills anidadas, `.system/`, `agents/openai.yaml`, `.mdc`, YAML multilínea, symlinks compartidos, copias idénticas, divergencias e ignorados). **20 rondas alternadas**, paridad JSON 100 % verificada (`./bench/compare.sh`, CPU `x86-64-v3`, todos `stripped`):

| Escáner | Mediana (ms) | p95 / mín (ms) | Binario stripped |
| :--- | ---: | ---: | ---: |
| **Blood `0.0.25` (cold)** | `55.927` | `86.067` / `36.274` | `1 100 816 B` *(CLI + TUI + sync + cache + diff + MCP)* |
| **Blood `0.0.25` (warm cache JSON)** | **`28.909`** | `52.849` / `23.671` | `1 100 816 B` |
| **Rust `1.100.1` (`overflow-checks=yes`)** | `57.497` | `68.143` / `41.234` | `464 672 B` *(solo CLI)* |
| **Rust `1.100.1` (default release)** | `55.646` | `69.329` / `34.709` | `463 640 B` *(solo CLI)* |

> **Lectura honesta:** en este corpus la caché caliente reduce el costo mediano a **0.52×** respecto a la ejecución en frío y **0.52×** respecto al mejor Rust, con paridad JSON total verificada (medición bajo carga variable del entorno; el gate usa ratios para no depender de la carga absoluta). El benchmark incluye un **gate opcional** (`./bench/compare.sh --gate`) que falla con exit `1` si la ganancia de caché o la brecha frente a Rust se degradan; los límites se pueden ajustar con `BENCH_MAX_WARM_VS_COLD`, `BENCH_MAX_WARM_VS_RUST` y `BENCH_MAX_COLD_VS_RUST` (por defecto `0.85`, `1.25`, `1.25`). El resultado queda en `target/bench-report.md`.

---

## Arquitectura modular

```text
chopux-blood/
├── package.blood      # Manifiesto v0.7.0 · caps: [.Fs, .Stdio, .Env, .Tty]
├── main.blood         # CLI, validación de flags y exit codes (0/1/2)
├── discovery.blood    # Catálogo de 8 familias globales + local
├── metadata.blood     # Parser YAML/.mdc, agents/openai.yaml e invocation_mode
├── scanner.blood      # Recorrido acotado, file_id(), SHA-256 y caché
├── report.blood       # Structs JSON v1, conflictos, divergencias y salida humana
├── cache.blood        # Caché incremental JSON rápida, sin resolve() redundante, con recuperación ante corrupción
├── diff.blood         # Snapshots versionados y comparación determinista
├── sync.blood         # --dedupe / --sync con verificación recursiva y rollback
├── tui.blood          # TUI interactiva Andean Cyber-Loom 3.0 con portada (std.sys.Tty)
├── mcp.blood          # Servidor MCP stdio (JSON-RPC 2.0, 4 tools)
├── tests.blood        # 52 pruebas (MemFs, symlinks, SHA-256, TUI, dedupe/sync, MCP, caché)
├── schema/            # JSON Schema v1 para ScanReport, DiffReport y SyncReport
├── bench/             # Benchmark Blood vs Rust std puro + gate de rendimiento (--gate)
├── packaging/         # build-deb.sh (.deb + .tar.gz + SHA256SUMS), install.sh, .desktop, icono SVG y lanzador
├── docs/              # Prompt para Google Stitch y research de UI de escritorio (Blood ui vs Tauri y alternativas)
├── CHANGELOG.md       # Historial de versiones y cambios
└── LICENSE            # MIT · Alex II Lazo / Ryukami Labs
```

---

## Aviso pre-alfa

`chopux-blood` está compilado y probado con **Blood `v0.0.25`** (`store vintage #e480e909`). Como Blood sigue en pre-alfa, las futuras versiones del compilador pueden requerir ajustes de sintaxis.
