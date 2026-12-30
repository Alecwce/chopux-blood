# chopux-blood

[English README](README.en.md) · [Guía de integración MCP](docs/mcp-integration.md) · [Changelog](CHANGELOG.md)

Auditor, diagnosticador (`doctor`), sincronizador seguro con `plan_id`, servidor MCP y TUI interactiva ultrarrápida para *skills*, reglas y subagentes de IA (`SKILL.md`, `.mdc`, `.md`, `agents/openai.yaml`), escrito desde cero en **Blood `0.0.25`**.

- **14 módulos propios** en Blood puro, cero dependencias externas de runtime (`ldd` depende únicamente de `libc.so.6`).
- **~1.2 MB** ELF nativo frente a **76 MB** de un cliente de escritorio Tauri/WebKit.
- **Pruebas automatizadas en Blood** (`MemFs`, `TempDir`, symlinks, YAML, SHA-256, caché v2, diff, TUI, dedupe/sync con `plan_id` + rollback + limpieza verificada, `doctor`, MCP, autocompletado) y **0 hallazgos en `blood lint`**.
- **Paridad del escáner verificada**: `./bench/compare.sh` verifica paridad JSON 100 % únicamente para **`ScanReport`** frente al escáner de referencia en Rust (`bench/rust_scanner.rs`); no implica paridad de todo el producto (TUI, `sync`, `doctor`, MCP).

Autor: **Alex II Lazo** (`@Alecwce`) · **Ryukami Labs** · Licencia **MIT**.

> **Nota de rama:** la versión oficial declarada en `package.blood` sigue siendo **`0.7.0`** mientras las mejoras de integridad, `chopux-blood doctor`, esquemas y DX viven en la rama `feat/v0.8.0-doctor`.

---

## Características principales

- **Autodescubrimiento multiagente (`--auto`)**: 8 familias globales (`global`, `claude-code`, `cursor`, `codex`, `windsurf`, `amp`, `antigravity`, `opencode`) + raíces locales (`skills`, `.skills`). Conserva `.system/` de Codex y filtra ruido documental (`README.md`, `CHANGELOG.md`, `AGENTS.md`, etc.).
- **Chopux Doctor (`doctor` / `doctor --json`)**: diagnóstico **estrictamente de solo lectura** (ni siquiera escribe `--cache`) que detecta:
  - Skills duplicadas idénticas (`DR-DUP-001`) y contenido igual con distinto nombre (`DR-DUP-002`).
  - Contenido divergente por SHA-256 (`DR-DIV-001`).
  - Enlaces simbólicos rotos (`DR-LNK-001`).
  - Metadatos YAML/`.mdc`/`openai.yaml` inválidos o UTF-8 corrupto (`DR-META-001..004`).
  - Diferencias de `invocation_mode` entre agentes (`DR-INV-001`) o conflictos entre frontmatter y `agents/openai.yaml` (`DR-INV-002`).
  - Configuraciones inconsistentes: `HOME` ausente, respaldos `.chopux-bak` residuales, `--hub` inválido, `--targets` desconocido, cobertura parcial por `max_files`/`max_depth` (`DR-CFG-001..006`, imprimiendo `cobertura=parcial (inventario incompleto)`).
  - Directorios o archivos inaccesibles / `permission_denied` (`DR-ACC-001`).
  - Skills compartidas correctamente por symlink o identidad física (`DR-SHR-001`).
- **Deduplicación y sincronización con vinculación de plan (`--dedupe`, `--sync`)**:
  - *Dry-run* por defecto con **`plan_id`** determinista (SHA-256 del modo, hub, `keep_backups`, `max_files`, filtro y destinos ordenados, raíces canonicalizadas, inventario, árboles recursivos, symlinks y estado de destinos).
  - Con `--targets`, todas las escrituras (enlaces, respaldos, renombrados y deduplicación) se limitan estrictamente a las raíces de destino seleccionadas e instaladas usando coincidencia canónica exacta (nunca por subcadena de ruta). Filtros vacíos tras normalizar (p. ej. `","`) se rechazan.
  - `--apply` exige **`--plan-id <ID>`** o **`--plan-file <plan.json>`**. Si cambia cualquier archivo o parámetro con efecto real después del dry-run, el plan se invalida (`plan_stale`) y aborta con **0 escrituras**.
  - Nunca sobrescribe archivos, symlinks ni respaldos `.chopux-bak` existentes (verificación fail-closed con `lstat`). Antes de borrar un respaldo, vuelve a comprobar enlace, origen y digest/identidad del propio respaldo; ante cualquier incertidumbre lo conserva en `backups_kept` y reporta `limpieza_pendiente`.
  - Ejecuta con **journal en memoria y rollback inverso** ante fallos de I/O durante la ejecución. *Limitaciones:* un journal en memoria **no** recupera un corte de energía ni `SIGKILL` (en ese caso los respaldos `.chopux-bak` diferidos permanecen en disco y `chopux-blood doctor` los señala como `DR-CFG-002`); además, Blood `0.0.25` `std.sys.Fs` no expone `RENAME_NOREPLACE`, por lo que existe una ventana TOCTOU residual entre `lstat` y `rename` ante un actor externo concurrente.
- **Servidor MCP por stdio (`--mcp`)**: JSON-RPC 2.0 (sin red) con tools `scan_skills`, `doctor`, `diff_snapshot`, `plan_sync` y `apply_sync` (esta última exige `confirm: true` **y** `plan_id` vigente). Ver [docs/mcp-integration.md](docs/mcp-integration.md).
- **TUI interactiva Andean Cyber-Loom (`--tui`)**: portada animada, 5 pestañas (`Conflictos`, `Compartidas`, `Todas`, `Invocación`, `Issues`), búsqueda `/`, panel de sync dry-run (`s`), diff textual acotado y seguro, filtro por agente (`a`), orden (`o`), ayuda (`?`).
- **Caché incremental v2, snapshots, diff y gates CI**: `--cache FILE` incluye identidad física y `ctime` de `agents/openai.yaml`; `--max-files N` permite escalar más allá del límite por defecto de `5000` entradas.
- **Autocompletado de shell**: `--completions bash|zsh|fish` (también empaquetado en `.deb` y `.tar.gz`).
- **JSON Schema v1**: [`scan-report.v1.schema.json`](schema/scan-report.v1.schema.json), [`diff-report.v1.schema.json`](schema/diff-report.v1.schema.json), [`sync-report.v1.schema.json`](schema/sync-report.v1.schema.json) y [`doctor-report.v1.schema.json`](schema/doctor-report.v1.schema.json).

---

## Instalación (Linux `x86_64`)

### Opción 1 — Script portable (sin `sudo`, verifica SHA-256)

```bash
curl -fsSL https://raw.githubusercontent.com/Alecwce/chopux-blood/main/packaging/install.sh | bash
```

Para instalar solo el binario sin la entrada `.desktop`, usa `--no-desktop` o `CHOPUX_BLOOD_NO_DESKTOP=1`.

### Opción 2 — Paquete `.deb` (Ubuntu / Debian / Linux Mint)

```bash
sudo dpkg -i chopux-blood_0.7.0_amd64.deb
```

El script `packaging/build-deb.sh` detecta automáticamente la versión mínima real de `GLIBC` requerida por el binario compilado (`libc6 (>= 2.34)` en `x86_64` actual) e incluye autocompletados `bash`, `zsh` y `fish`.

### Opción 3 — Compilar desde código (`blood 0.0.25` + Clang/LLD)

```bash
export PATH="$HOME/.blood/bin:$PATH"
blood check && blood lint && blood test
blood build chopux_blood.main --release --opt 3 --lto thin -o target/chopux-blood
strip target/chopux-blood

# Empaquetar .deb + .tar.gz + SHA256SUMS.txt en dist/
./packaging/build-deb.sh
```

---

## Uso rápido

```bash
# Versión, ayuda y autocompletado
chopux-blood --version
chopux-blood --help
chopux-blood --completions bash > ~/.local/share/bash-completion/completions/chopux-blood

# Diagnóstico solo lectura
chopux-blood doctor
chopux-blood doctor --json
chopux-blood doctor --strict

# Autodescubrimiento y escaneo JSON v1
chopux-blood --auto
chopux-blood --auto --json
chopux-blood --auto --max-files 20000 --json

# Flujo seguro de deduplicación / sincronización vinculado a plan_id
chopux-blood --dedupe --json > plan.json
chopux-blood --dedupe --apply --plan-file plan.json
# o pasando el ID directamente (con las mismas opciones --targets y --keep-backups):
chopux-blood --sync --targets global,antigravity,opencode,codex --keep-backups
chopux-blood --sync --targets global,antigravity,opencode,codex --keep-backups --apply --plan-id <PLAN_ID_SHA256>

# Interfaz interactiva TUI y servidor MCP
chopux-blood --tui --auto
chopux-blood --mcp

# Snapshots, diff y gates CI
chopux-blood --auto --save-snapshot baseline.json
chopux-blood --auto --diff baseline.json --fail-on-diff
chopux-blood --auto --fail-on-drift
```

## Migración desde `--apply` sin plan

Antes, `--dedupe --apply` y `--sync --apply` (y `apply_sync` en MCP solo con `confirm: true`) recalculaban y aplicaban en el mismo paso. Ahora `--apply` sin `--plan-id` ni `--plan-file` falla con `plan_required` (exit `1`, 0 escrituras).

```bash
# Antes (ya rechazado)
chopux-blood --dedupe --apply

# Ahora — Opción A: archivo de plan (recomendada en scripts)
chopux-blood --dedupe --json > plan.json
# revisa plan.json antes de aplicar
chopux-blood --dedupe --apply --plan-file plan.json

# Ahora — Opción B: plan_id explícito
PID="$(chopux-blood --sync --targets codex,antigravity --json | jq -r '.plan_id')"
chopux-blood --sync --targets codex,antigravity --apply --plan-id "$PID"
```

En MCP: llama siempre `plan_sync` primero, revisa `structuredContent.plan_id`, y pasa `"plan_id"` junto con `"confirm": true` (y el mismo `"keep_backups"`, `"mode"`, `"hub"`, `"targets"`, `"roots"`) a `apply_sync`.

## Códigos de salida por comando

| Comando | `0` | `1` | `2` |
| :--- | :--- | :--- | :--- |
| Escaneo (`chopux-blood ...`) | Escaneo completado sin gates activados | `--fail-on-conflict`, `--fail-on-drift`, `--fail-on-diff` activado o error de codificación | Uso CLI inválido, snapshot `--diff` ilegible o fallo al guardar `--save-snapshot` |
| `doctor` | `healthy` o `warn` (sin `--strict` ni `--fail-on-*`) | `critical_count > 0`, o `warn` con `--strict`, o `--fail-on-conflict`/`--fail-on-drift` | Uso CLI inválido o flags incompatibles |
| `--dedupe` / `--sync` | Plan válido (dry-run o aplicado con 0 errores) | `plan_required`, `plan_stale`, `plan_valid: false` o `errors_count > 0` | Uso CLI inválido o `--plan-file` inválido/modo distinto |
| `--mcp` | EOF limpio en stdin | Error de I/O en stdio | Flags incompatibles con `--mcp` |
| `--tui` | Salida normal sin gates activados | Error de terminal o gate activado al salir | `--tui` sin TTY o flags incompatibles |

---

## Arquitectura modular

```text
chopux-blood/
├── package.blood       # Manifiesto v0.7.0 · caps: [.Fs, .Stdio, .Env, .Tty]
├── main.blood          # CLI, validación de flags, doctor/sync/mcp y exit codes
├── discovery.blood     # Catálogo de 8 familias globales + local y clasificación IoKind
├── metadata.blood      # Parser YAML/.mdc, openai.yaml y validador de metadatos
├── scanner.blood       # Recorrido acotado configurable (--max-files), file_id(), SHA-256
├── report.blood        # Structs JSON v1, conflictos, divergencias y salida sanitizada
├── cache.blood         # Caché incremental JSON v2 (con identidad/ctime de openai.yaml)
├── diff.blood          # Snapshots versionados y comparación determinista
├── sync.blood          # plan_id SHA-256, validación de vigencia, journal y rollback
├── doctor.blood        # Diagnóstico solo lectura con severidades y recomendaciones
├── completions.blood   # Generador de autocompletado bash / zsh / fish
├── tui.blood           # TUI interactiva Andean Cyber-Loom (std.sys.Tty)
├── mcp.blood           # Servidor MCP stdio (JSON-RPC 2.0, 5 tools)
├── tests.blood         # Suite automatizada (MemFs, TempDir, integridad, doctor, MCP, TUI)
├── schema/             # JSON Schema v1 (scan, diff, sync, doctor)
├── docs/               # Integración MCP, notas UI y prompt Stitch
├── bench/              # Benchmark Blood vs Rust std puro + gate (--gate)
├── packaging/          # build-deb.sh, install.sh, .desktop, icono SVG y lanzador
└── .github/workflows/  # CI reproducible con Blood 0.0.25 verificado por SHA-256
```

---

## Aviso pre-alfa

`chopux-blood` está compilado y probado con **Blood `v0.0.25`** (`store vintage #e480e909`). Como Blood sigue en pre-alfa, futuras versiones del compilador pueden requerir ajustes de sintaxis o de biblioteca estándar.
