# Prompt e ideas para Google Stitch — Chopux Blood Desktop

> Objetivo: generar una maqueta de **UI de escritorio** para `chopux-blood` coherente con la TUI **Andean Cyber-Loom 3.0**. Es solo diseño/prototipo visual; todavía no se implementa en el repo.

## Prompt principal (copiar y pegar en Google Stitch)

```text
Design a polished desktop application UI for "Chopux Blood", a fast native skill auditor and synchronizer for AI coding agents (Claude Code, Codex, Cursor, OpenCode, Windsurf, Gemini, Amp, Antigravity). The app language is Spanish.

Visual direction: "Andean Cyber-Loom" — a fusion of pre-Columbian Andean textile geometry and a modern cyberpunk developer tool. Dark, confident, calm, premium. Not a generic SaaS dashboard, not neon overload.

Canvas: desktop app window 1440x900, dense but breathable, desktop-first (also show one compact 1100x720 variant if possible).

Color tokens:
- Background / obsidian: #141019
- Elevated surface: #231D2B
- Surface stroke: #3E364A
- Primary crimson: #E11D48
- Accent amber/gold: #F59E0B
- Accent lagoon cyan: #06B6D4
- Accent violet: #A78BFA
- Primary text (bone): #F4F0EA
- Muted text: #8A828E
Use translucent dark panels with 1px gradient strokes (crimson → amber → cyan), subtle woven-grid line patterns in the background, rounded 14–18px corners, soft inner highlights, and restrained glow only on active elements.

Brand mark: geometric diamond / chakana emblem with a central eye and thread lines, like a woven loom. Wordmark "CHOPUX·BLOOD" in a strong geometric sans (Space Grotesk or Sora); UI text in Inter; paths and SHA-256 hashes in JetBrains Mono.

App shell:
- Left sidebar (240px): emblem + "Chopux Blood" and small version "v0.7.0 · Blood"; navigation items: Portada, Conflictos, Compartidas, Todas, Invocación, Issues; bottom block with scan roots status and theme toggle.
- Top command bar: global search "/ Buscar skill o ruta", agent filter chips (todos, claude, codex, cursor, opencode...), sort control, refresh button, and a primary button "Plan de sync".
- Main content area: dense master-detail layout.
- Bottom status strip: "skills 329 · únicas 62 · compartidas 60 · conflictos 1 · issues 0", "TUI · MCP · local-first", keyboard hint.

Screen 1 — Portada / Dashboard:
Hero card with animated-looking loom emblem, headline "Andean Cyber-Loom", subtitle "Auditor y sincronizador de skills para agentes IA", progress bar "tejiendo skills…", CTA buttons "Escanear ahora" and "Abrir TUI".
Below: 4 metric cards (Skills, Únicas, Compartidas, Conflictos) and a "Salud del lienzo" panel with a radial or segmented gauge. A "Actividad reciente" list with timestamps and status pills. A "Raíces monitoreadas" panel listing agent families with tiny status dots.

Screen 2 — Conflictos (master-detail):
Left: list of skills with name, agent pills, path, and status badges "DIVERGED" (crimson) or "IDENTICAL COPY" (amber). Search and severity filter at top. Row selected state with crimson left bar and soft crimson tint.
Right detail panel: skill name, status badge, agent/path list, SHA-256 hashes in monospace, invocation mode; a clean side-by-side or unified diff viewer with line numbers, crimson removals and cyan additions; a recommendation callout ("Inspeccionar diff: versiones desincronizadas" or "Unificar copias idénticas con symlinks"); action buttons: "Ver rutas", "Copiar diff", "Plan de sync".

Screen 3 — Plan de sync (dry-run):
Modal or dedicated view with safety-first tone. Summary chips: modo sync, previstas, aplicadas, omitidas, errores. Grouped actionable list: enlazar skill (amber), omitida por divergencia (crimson), propagar (cyan), with skill name, agent, target path. A prominent safety banner: "Simulación dry-run: no se modificará nada hasta confirmar". Primary button "Aplicar con backup" (disabled until explicit confirmation checkbox/type-to-confirm), secondary "Cancelar".

Screen 4 — Todas / Biblioteca:
Data table or card-grid toggle for all skills. Columns: nombre, agente, modo de invocación (user-invoked violet / model-invoked muted), ruta, estado. Left filter rail with agent families, format, invocation mode; top search and sort. Hover row reveals quick actions (copy path, reveal). Include an empty-state illustration using the diamond emblem for "Sin resultados".

Screen 5 — Issues:
List of audit issues grouped by severity/kind, with path and detail, empty state when clean ("Lienzo limpio, 0 issues"). Right panel shows suggestions.

Screen 6 — Ajustes / MCP:
Two-column settings: roots toggles per agent, cache file, default hub, targets; MCP server card with a copy-ready JSON snippet for Claude/Codex/OpenCode, status "activo · stdio", and "probar conexión". Theme selector (Oscuro / Claro), accent selector, about card with version and license MIT.

Quality bar: WCAG AA+ contrast, clear focus states, consistent 8px spacing grid, realistic Spanish microcopy, realistic data (e.g. skills: impeccable, review, deploy, format), no fake charts without labels, no lorem ipsum, no stock photos. Deliver cohesive high-fidelity screens that feel like one real product.
```

## Ideas extra para iterar en Stitch

1. **Variante clara (Light Loom)**: mismo layout sobre hueso `#FAF7F2` con tinta `#1B1720`, bordes cálidos y acentos más saturados; útil para modo día.
2. **Portada alternativa editorial**: split vertical 55/45 con el emblema grande a la izquierda y tarjetas de métricas apiladas a la derecha.
3. **Vista de detalle con diff grande**: panel derecho a pantalla completa con selector de dos versiones (`A` / `B`) y minimapa de líneas.
4. **Onboarding de primer escaneo**: 3 pasos ilustrados (detectar raíces → escanear → revisar conflictos) con barra de progreso y opción «Abrir TUI».
5. **Estado vacío / todo limpio**: celebración sobria con el emblema y texto «Lienzo limpio · 0 conflictos».
6. **Micro-interacciones**: especificar en el prompt de seguimiento que la barra «tejiendo skills…» avance, los chips de agente tengan hover suave y el emblema rote o pulse lentamente.
7. **Móvil/compacto (opcional)**: si luego se piensa en panel remoto vía Tailscale/WebOS, pedir versión responsive 390x844 con navegación inferior.

## Prompts de seguimiento útiles

```text
Keep the exact same Andean Cyber-Loom design system, colors, typography and layout grid. Now design the "Plan de sync" confirmation dialog as an overlay with a subtle dark scrim, showing the dry-run safety notice, grouped action rows, and a disabled primary button until a "Entiendo que se crearán symlinks" checkbox is checked.
```

```text
Create a light theme variant of the same Chopux Blood desktop app: bone background #FAF7F2, ink text #1B1720, same crimson/amber/cyan/violet accents, softer borders, glass panels, identical structure and Spanish copy.
```

## Notas de implementación futura (no vinculantes para Stitch)

- La UI de escritorio debería consumir el mismo núcleo/servidor MCP o los comandos existentes; no duplicar lógica de escaneo/sync.
- Cualquier acción destructiva debe seguir siendo **dry-run por defecto**, con confirmación explícita para `--apply` y backup atómico.
- La TUI actual (`--tui --auto`) y el lanzador `.desktop` siguen siendo la interfaz oficial hasta que exista una decisión explícita sobre la UI de escritorio.
