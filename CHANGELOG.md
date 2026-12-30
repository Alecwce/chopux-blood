# Changelog

Todos los cambios relevantes de `chopux-blood`. El formato sigue [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/) y el proyecto usa versionado semántico.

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
