# Changelog

Todos los cambios relevantes de `chopux-blood`. El formato sigue [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/) y el proyecto usa versionado semántico.

## [0.8.0] - 2026-12-30

### Añadido
- **Chopux Doctor (`doctor` y `doctor --json`)**: diagnóstico estrictamente de solo lectura (no crea ni modifica `--cache`). Detecta duplicados (`DR-DUP-001/002`), divergencias SHA-256 (`DR-DIV-001`), enlaces rotos (`DR-LNK-001`), metadatos YAML/`.mdc`/`openai.yaml` y UTF-8 inválidos (`DR-META-001..004`), diferencias de `invocation_mode` (`DR-INV-001/002`), inconsistencias de configuración y cobertura parcial (`DR-CFG-001..006`, línea `cobertura=parcial (inventario incompleto)`), directorios inaccesibles (`DR-ACC-001`) y skills compartidas correctamente (`DR-SHR-001`).
- **Vinculación de planes (`plan_id` SHA-256)**: `--dedupe` y `--sync` generan un identificador canónico invariante al orden que incluye modo, `hub`, `keep_backups`, `max_files`, filtro y destinos, raíces canonicalizadas, inventario, issues y digests de árboles/destinos. Nuevos flags `--plan-id`, `--plan-file` y `--keep-backups`.
- **`--max-files N` efectivo** propagado a escaneo, `doctor`, `sync`, `dedupe` y MCP (`plan_sync`/`apply_sync`).
- **Autocompletado de shell (`--completions bash|zsh|fish`)**, incluido también en `.deb` y `.tar.gz`.
- **JSON Schema v1 de `DoctorReport`** (`schema/doctor-report.v1.schema.json`) y campos opcionales retrocompatibles en `schema/sync-report.v1.schema.json`.
- **Documentación y CI**: `README.en.md`, `docs/mcp-integration.md`, `bench/scale_bench.py` y `.github/workflows/ci.yml` descargando Blood `0.0.25` con verificación SHA-256 previa a la extracción y ejecución.
- **Tool MCP `doctor`** de solo lectura.

### Cambiado
- **Ruptura segura de `--apply` sin plan**: CLI `--dedupe --apply` / `--sync --apply` exigen `--plan-id` o `--plan-file`; MCP `apply_sync` exige `plan_id` y `confirm: true`. Si cambia el filesystem o una opción con efecto real tras el dry-run, el plan se invalida (`plan_stale`) con 0 escrituras.
  - **Migración:** genera primero un plan dry-run (`chopux-blood --sync --targets ... --json > plan.json`) y luego aplica con `--apply --plan-file plan.json` o `--apply --plan-id <ID>` manteniendo las mismas opciones (`--targets`, `--keep-backups`, `--max-files`).
- **Restricción estricta de escrituras por `--targets`**: con selección explícita, todas las escrituras (enlaces, respaldos, renombrados y deduplicación) se limitan a los destinos elegidos e instalados mediante comprobación canónica exacta de ancestros (`is_descendant_of`). Filtros vacíos tras normalizar (p. ej. `","`) se rechazan.
- **Caché incremental v2** con `openai_physical_id` y `openai_changed_ns` para `agents/openai.yaml`.
- **Empaquetado**: `packaging/build-deb.sh` detecta la versión mínima real de `GLIBC` (`libc6 (>= 2.34)`), incluye autocompletados/docs/esquemas y usa el contacto público GitHub noreply del mantenedor (sobreescribible con `CHOPUX_MAINTAINER`). `packaging/install.sh` añade `--no-desktop` y limpieza con `trap`.

### Corregido
- Limpieza verificada de respaldos (`cleanup_backups`): antes de eliminar cada `.chopux-bak`, revalida enlace, origen y digest/identidad del respaldo; si hay incertidumbre lo conserva en `backups_kept` y reporta `backup_cleanup`.
- Restauración condicionada (`restore_backup_if_vacant`): si el destino está ocupado al fallar `symlink()` o en `rollback_journal`, conserva tanto destino como respaldo (`rollback_failed`).
- Framing MCP endurecido: descarta líneas >256 KiB hasta `\n` (`-32600`), maneja UTF-8 inválido (`-32700`) sin cerrar el servidor y distingue `id` ausente de `id: null` (`-32600`).
- `tui_compute_diff` ahora lee archivos de forma acotada y sin seguir symlinks (`read_skill_file_ro`).

### Limitaciones y requisitos
- **Requisitos:** Linux `x86_64`, `libc6 >= 2.34`. Para compilar desde código: `Blood 0.0.25` (pre-alfa), `Clang 16+` y `LLD`.
- **Rollback y TOCTOU:** el journal de reversión vive en memoria y **no** recupera `SIGKILL` ni cortes de energía (los respaldos `.chopux-bak` diferidos permanecen en disco y `doctor` los reporta como `DR-CFG-002`). `std.sys.Fs` en Blood `0.0.25` no expone `RENAME_NOREPLACE`, por lo que existe una ventana TOCTOU residual entre `lstat` y `rename`.
- **Paridad:** `./bench/compare.sh` verifica paridad JSON únicamente para `ScanReport` frente a `bench/rust_scanner.rs`.

## [0.7.0] - 2026-12-29

### Añadido
- **Portada animada de la TUI (Andean Cyber-Loom 3.0)**: emblema geométrico con paleta carmesí/oro/laguna/púrpura, métricas del escaneo, barra de progreso «tejiendo skills…», cierre con cualquier tecla y reapertura con `c`; incluye variante compacta para terminales pequeñas.
- **Header, pestañas tipo chip, panel de detalles y footer rediseñados** en la TUI, con divisor vertical, fila activa carmesí y ayuda contextual enmarcada.
- **Lanzador de escritorio `.desktop` + icono SVG + wrapper `chopux-blood-launcher`**: abre la TUI (`chopux-blood --tui --auto`) en el emulador de terminal disponible (GNOME Terminal, Konsole, Kitty, Alacritty, Foot, Xfce Terminal, WezTerm, XTerm, etc.).
- `packaging/install.sh` instala el lanzador en `~/.local/share/applications` (se puede omitir con `CHOPUX_BLOOD_NO_DESKTOP=1`); `.tar.gz` y `.deb` incluyen `.desktop`, icono y wrapper.

### Cambiado
- Documentación, pruebas (52/52) y versión actualizadas a `0.7.0`.
- Nuevas notas en `docs/`: prompt/ideas para Google Stitch (`docs/stitch-prompt.md`) e investigación de UI de escritorio con Blood y alternativas a Tauri (`docs/desktop-ui-research.md`).

## [0.6.0] - 2026-12-29

### Añadido
- **Servidor MCP por stdio (`--mcp`)**: JSON-RPC 2.0 con herramientas `scan_skills`, `diff_snapshot`, `plan_sync` y `apply_sync` (esta última exige `confirm=true`). Sin red ni dependencias externas.
- **JSON Schema v1** en `schema/` para `ScanReport`, `DiffReport` y `SyncReport`.
- **TUI Andean Cyber-Loom 2.0**: panel lateral con plan real de sincronización dry-run, diff textual de skills divergentes, búsqueda por nombre/ruta, filtro por agente, ordenación por nombre/agente/estado, ayuda contextual, ancho Unicode correcto y redibujo al redimensionar.
- **Gate de rendimiento** (`./bench/compare.sh --gate`) con paridad JSON obligatoria y límites configurables frente a Rust.
- **`--version` / `-V`** para consultar la versión compilada desde scripts y paquetes.
- **`CHANGELOG.md`** y empaquetado ampliado con `LICENSE`, `CHANGELOG.md` y `schema/` en los artefactos.

### Cambiado
- **Caché incremental realmente rápida**: el recorrido reutiliza rutas canónicas y evita `resolve()`/`readlink` redundantes; solo reescribe la caché cuando detecta cambios o necesita repararla. En el corpus de benchmark la caché caliente pasa a ser ~0.6× del costo en frío.
- **Núcleo endurecido**: catálogo único de raíces con propagación selectiva, versión centralizada, escrituras atómicas de caché/snapshot, lectura no bloqueante sin seguir symlinks, límite de 64 MiB para digests y contabilidad correcta de `install_link`.
- **Empaquetado**: `build-deb.sh` y `bench/compare.sh` leen la versión desde `package.blood`; el empaquetado valida que `APP_VERSION` coincida con el manifiesto.
- README, pruebas y métricas actualizadas a la versión `0.6.0`.

### Corregido
- Inconsistencias de contabilidad al instalar enlaces y raíces de solo lectura (windsurf).
- Invalidación de caché al borrar archivos y resolución de skills enlazadas por symlink.

## [0.5.0] - 2026-12-28

### Añadido
- Deduplicación y sincronización seguras (`--dedupe`, `--sync`) con dry-run por defecto, verificación recursiva SHA-256, backup/rollback atómico e idempotencia.
- Vista previa de sincronización en TUI, licencia MIT y documentación de release.

## [0.4.0] - 2026-12-28

### Añadido
- TUI nativa Andean Cyber-Loom con `std.sys.Tty`.
- Optimización guiada por perfil y benchmark justo frente a Rust `std`.

## [0.3.0] - 2026-12-28

### Añadido
- Detección de divergencias con SHA-256, caché incremental, snapshots/diff y gates de CI (`--fail-on-*`).

## [0.2.0] - 2026-12-28

### Añadido
- Descubrimiento multiagente, parser YAML/`.mdc`, auditoría de `agents/openai.yaml` e `invocation_mode`.

## [0.1.0] - 2026-12-28

### Añadido
- Escáner real de `SKILL.md`, pruebas con `MemFs` y benchmark frente a Rust.
- Identidad física canónica, dedupe seguro por symlinks y límites de seguridad.
