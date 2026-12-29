# chopux-blood

Auditor, sincronizador y TUI interactiva ultrarrápida de *skills*, reglas y subagentes de IA (`SKILL.md`, `.mdc`, `.md`, `agents/openai.yaml`) escrito desde cero en **Blood `0.0.25`**.

- **11 módulos propios** (`2 334` líneas en Blood puro, cero dependencias externas de runtime: `ldd` depende únicamente de `libc.so.6`).
- **725 KB** stripped ELF (`~270 KB` `.deb`) frente a **76 MB** de un cliente de escritorio Tauri/WebKit.
- **38/38 pruebas** (`MemFs`, symlinks, YAML, SHA-256, caché, diff, TUI, dedupe/sync atómico) y **0 hallazgos en `blood lint`**.
- **Paridad JSON 100 % verificada** contra una implementación equivalente en Rust `1.100.1` (`std` puro).

Autor: **Alex II Lazo** (`@Alecwce`) · **Ryukami Labs** · Licencia **MIT**.

---

## Características principales (`v0.5.0`)

- **Autodescubrimiento multiagente (`--auto`)**: 8 familias globales (`global`, `claude-code`, `cursor`, `codex`, `windsurf`, `amp`, `antigravity`, `opencode`) + raíces locales (`skills`, `.skills`). Conserva `.system/` de Codex y filtra ruido documental (`README.md`, `CHANGELOG.md`, `AGENTS.md`, etc.).
- **Identidad física y symlinks**: canonicaliza rutas y usa `dev`/`inode` (`stat.file_id()`) para separar **instalaciones compartidas** (symlinks al mismo destino) de **conflictos reales**.
- **Parser YAML real y `.mdc`**: BOM UTF-8, CRLF, cierre obligatorio (`---`/`...`), claves raíz + `policy:`, multilínea `|`/`>`, escapes, comentarios `#`, `globs`, `alwaysApply`, `agents/openai.yaml` e `invocation_mode` (`user-invoked` / `model-invoked` + `invocation_mismatch`).
- **Detección de divergencias con SHA-256**: separa **`identical_copy`** (seguro de unificar con symlinks) de **`diverged`** (versiones desincronizadas, p. ej. rutas específicas por agente).
- **Deduplicación y sincronización segura (`--dedupe`, `--sync`)**: *dry-run* por defecto (exige `--apply`), verifica **la carpeta completa** por SHA-256 antes de tocar nada, nunca toca skills `diverged`, hace reemplazo atómico con backup/rollback y es 100 % idempotente.
- **TUI interactiva Andean Cyber-Loom (`--tui`)**: 5 pestañas (`Conflictos`, `Compartidas`, `Todas`, `Invocación`, `Issues`), búsqueda `/`, re-escaneo `r`, vista previa de sincronización `s`, paleta TrueColor carmesí/oro/laguna/púrpura y restauración garantizada de terminal.
- **Caché incremental, snapshots, diff y gates CI**: `--cache FILE`, `--save-snapshot FILE`, `--diff FILE`, `--fail-on-conflict`, `--fail-on-drift`, `--fail-on-diff` (`0` limpio, `1` gate activado, `2` error CLI).

---

## Instalación rápida (Linux `x86_64`)

### Opción 1 — Script portable (sin `sudo`, verifica SHA-256)

```bash
curl -fsSL https://raw.githubusercontent.com/Alecwce/chopux-blood/main/packaging/install.sh | bash
```

### Opción 2 — Paquete `.deb` (Ubuntu / Debian / Linux Mint)

Descarga `chopux-blood_0.5.0_amd64.deb` desde [Releases](https://github.com/Alecwce/chopux-blood/releases/latest) e instala:

```bash
sudo dpkg -i chopux-blood_0.5.0_amd64.deb
```

Solo declara `Depends: libc6 (>= 2.27)`.

### Opción 3 — Compilar desde código (`blood 0.0.25` + Clang/LLD)

```bash
blood check && blood lint && blood test
blood build chopux_blood.main --release --opt 3 --lto thin -o target/chopux-blood
strip target/chopux-blood
```

---

## Uso rápido

```bash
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

# Snapshot, diff y gate para CI
chopux-blood --auto --save-snapshot baseline.json
chopux-blood --auto --diff baseline.json --fail-on-diff
chopux-blood --auto --fail-on-drift
```

Atajos TUI: `↑`/`↓` o `j`/`k` mover · `1–5`/`Tab`/`Shift-Tab` pestaña · `/` filtrar · `s` preview de sync · `r` re-escanear · `q` o `Ctrl-C` salir.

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

| Escáner | `v0.4.0` mediana (carga baja) | `v0.5.0` mediana / mín | Binario stripped |
| :--- | ---: | ---: | ---: |
| **Blood `0.0.25` (cold)** | `26.309 ms` | `49.387 ms` / `30.102 ms` | `742 352 B` *(CLI + TUI + sync + cache + diff)* |
| **Blood `0.0.25` (warm cache JSON)** | `37.214 ms` | `51.796 ms` / `27.819 ms` | `742 352 B` |
| **Rust `1.100.1` (`overflow-checks=yes`)** | `21.052 ms` | `36.586 ms` / `23.584 ms` | `464 672 B` *(solo CLI)* |
| **Rust `1.100.1` (default release)** | `19.769 ms` | `37.812 ms` / `19.760 ms` | `463 640 B` *(solo CLI)* |

> **Nota honesta:** Blood `0.0.25` (pre-alfa) corre a **~1.3×** de Rust `1.100.1` en este workload real con SHA-256 + YAML + JSON. En corpus pequeños (600 archivos) con la *page cache* de Linux caliente, la caché JSON (`--cache`) **no acelera** el escaneo porque deserializar y reescribir todo el JSON cuesta más que releer los archivos desde RAM.

---

## Arquitectura modular

```text
chopux-blood/
├── package.blood      # Manifiesto v0.5.0 · caps: [.Fs, .Stdio, .Env, .Tty]
├── main.blood         # CLI, validación de flags y exit codes (0/1/2)
├── discovery.blood    # Catálogo de 8 familias globales + local
├── metadata.blood     # Parser YAML/.mdc, agents/openai.yaml e invocation_mode
├── scanner.blood      # Recorrido acotado, file_id(), SHA-256 y caché
├── report.blood       # Structs JSON v1, conflictos, divergencias y salida humana
├── cache.blood        # Caché incremental JSON con recuperación ante corrupción
├── diff.blood         # Snapshots versionados y comparación determinista
├── sync.blood         # --dedupe / --sync con verificación recursiva y rollback
├── tui.blood          # TUI interactiva Andean Cyber-Loom (std.sys.Tty)
├── tests.blood        # 38 pruebas (MemFs, symlinks, SHA-256, TUI, dedupe/sync)
├── bench/             # Benchmark justo Blood vs Rust std puro
└── packaging/         # build-deb.sh (.deb + .tar.gz + SHA256SUMS) e install.sh
```

---

## Aviso pre-alfa

`chopux-blood` está compilado y probado con **Blood `v0.0.25`** (`store vintage #e480e909`). Como Blood sigue en pre-alfa, las futuras versiones del compilador pueden requerir ajustes de sintaxis.
