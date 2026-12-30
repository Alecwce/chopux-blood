# Investigación: UI de escritorio con Blood y alternativas a Tauri

Fecha: 2026-12-29. Datos de repositorios/Releases consultados vía GitHub API ese día. Proyecto evaluado: `chopux-blood` (CLI + TUI en Blood `0.0.25`, binario `1.1 MB` stripped, `ldd` solo `libc.so.6`).

## Resumen ejecutivo

- **Sí se puede crear una app de escritorio nativa en Blood hoy**: Blood trae el paquete propio `ui` (`pkg/ui`), con ventanas nativas por GPU, layout, controles, animación, accesibilidad, teclado y tests headless. No es un mito ni está abandonado: el repo tiene 23.7k estrellas, sigue muy activo y `v0.0.26` salió el 2026-12-28.
- **Pero está en pre-alpha y el setup Linux pesa**: para abrir ventana real pide **Clang 19+**, driver Vulkan, **wgpu-native v29** y paquetes de desarrollo de Wayland, XCB, xkbcommon, FreeType, HarfBuzz y Fontconfig. Sin renderer, `ui.run` simplemente devuelve `2`.
- **En esta máquina**: Blood `0.0.25` está instalado; el probe en Blood compiló (`blood check` OK), pero el binario GUI sin `wgpu-native` imprime `built without the wgpu-native v29 renderer` y sale con `2`. Además hay Clang `18.1.3` (no 19), aunque el probe sin renderer compiló igual. Al intentar enlazar `wgpu-native v29.0.1.1` desde `/tmp/opencode`, el sandbox de Blood `0.0.25` rechazó headers fuera del root del paquete (`refused external package ui ... webgpu.h is outside package root`). Para probar en serio: Blood `0.0.26`, vendorizar headers/libs o instalarlas en ruta del sistema.
- **Recomendación**: mantener la TUI + lanzador `.desktop` como interfaz oficial (ya hecho en v0.7.0) y, si se quiere UI gráfica, hacer primero un **spike acotado** de una sola pantalla (lista + detalle, sin sync destructivo) con `ui` en Blood. Si el spike duele por toolchain, elegir alternativa según prioridad: **Slint / egui / iced** si se acepta Rust nativo; **Wails v3** si se acepta Go + webview; **no volver a Tauri** salvo que se necesite su ecosistema de plugins/updater.

---

## 1. Blood `pkg/ui`: qué ofrece de verdad

Verificado en `blood guide ui`, en el README local del paquete cacheado (`~/.cache/blood/v1/pkgs/76cd50b4.../README.md`) y compilando un probe real en `/tmp/opencode/blood-ui-probe.4HSjhn`.

### Lo que tiene

- API retenida con `draw(State, mut View<Msg>)` + `on(State, Msg, Cmds<Msg>)` y entrada `ui.run("Título", w, h, State{}, draw, on)` (devuelve `0` al cerrar, `2` si no abre).
- Multi-ventana/overlays con `ui.app.Runner`; diálogos/notificaciones/portapapeles con `ui.desktop` (en Linux devuelve `Unsupported`).
- Layout (`col`, `row`, `stack`, `scroll`, `grid`, `list`), estilos con hover/pressed/transiciones/springs, `ui.kit` con tabs, cards, dialogs, progress, toasts, sliders, etc.
- Texto con FreeType/HarfBuzz/Fontconfig en Linux, canvas vectorial, imágenes/iconos, teclado/IME, accesibilidad (macOS; en Linux AT-SPI está apagado).
- **Tests headless** con `ui.FakeShell` + `ui.OutlineText` y `ui.Window.headless(...)`; se puede validar lógica/frames sin ventana ni GPU.
- Hosts nativos por SO: macOS (`AppKit/Metal`), Linux (`Wayland/X11 + wgpu/Vulkan`), Windows (`Win32/D3D12`, experimental).
- Paquete en el propio repo de Blood; se agrega con `Dep { name: "ui", source: .Blood, allow_ffi: true, allow_callbacks: ["blood_ui_live_relayout_cb"] }`.

### Evidencia del probe local

```text
blood check  -> ok: check
blood build  -> /tmp/opencode/uiprobe (1.1 MB)
ldd          -> libwayland-client, libxkbcommon, libxcb, libharfbuzz,
                libfontconfig, libfreetype, libc, libm...
./uiprobe    -> "ui linux: built without the wgpu-native v29 renderer; ..."
                exit=2
```

- El probe enlazó las libs de sistema porque los headers de desarrollo ya estaban instalados; **el binario GUI deja de depender solo de `libc.so.6`** y pasa a necesitar Wayland/XCB/xkbcommon/HarfBuzz/FreeType/Fontconfig + `libwgpu_native.so` + driver Vulkan.
- README oficial de `pkg/ui`: en Linux pide **Clang 19+**, Vulkan, `wgpu-native` v29 y dev packages; para pruebas headless el build sin dev packages sigue funcionando.
- Truco oficial para menos VRAM: recompilar `wgpu-native` cambiando `memory_hints`; los builds oficiales reservan bloques desde **128 MiB** de GPU y **64 MiB** visibles a CPU aunque la ventana sea diminuta.

### Límites a tener en cuenta

- Blood es **pre-alpha** (`v0.0.26` avisa: sin compatibilidad hacia atrás antes de 1.0). La sintaxis del proyecto `chopux-blood` está fijada a `0.0.25`; subir de versión exige migración.
- En Linux: sin lector de pantalla (AT-SPI off), sin IME en Wayland, sin scroll horizontal, bordes de triángulos sin antialias.
- El paquete cacheado **no trae `examples/`** (los ejemplos viven en el repo de Blood: `ui.checklist`, `ui.smoke`, `ui.motion_lab`); el README sí trae un contador completo.
- `ui.StyleId` dura un frame; hay trampas de memoización/`v.width()` que obligan a leer la documentación con calma.
- El renderer GPU real no lo pudimos verificar en esta máquina por la combinación `wgpu-native` ausente + Clang 18 + sandbox de includes externos de Blood `0.0.25`.

**Veredicto**: viable y muy alineado con la filosofía de `chopux-blood` (todo Blood, binario chico, diseño propio Andean Cyber-Loom), pero hoy es **experimental** y suma toolchain pesada. Un spike de una pantalla es razonable; migrar la app entera antes de validar el renderer local no.

---

## 2. Alternativas a Tauri (datos GitHub al 2026-12-29)

| Proyecto | Stack | Estrellas | Última release | Licencia | Fortalezas | Contras para `chopux-blood` |
| :--- | :--- | ---: | :--- | :--- | :--- | :--- |
| **Blood `pkg/ui`** | Blood puro + C nativo | 23.7k (repo Blood) | v0.0.26 (28-dic-2026) | MIT | Cero runtime extra en la lógica, API propia completa, headless tests, GPUs nativas, misma filosofía que el proyecto | Pre-alpha, Clang 19+, wgpu-native v29, libs de sistema, API joven, ejemplos fuera del paquete |
| **egui / eframe** | Rust inmediato | 33.1k | 0.38.1 (15-dic-2026) | Apache-2.0/MIT | Muy fácil de aprender, ideal para herramientas/dashboards, ecosistema y actividad enormes, web+nativo | Look no nativo por defecto, accesibilidad/IME básicos, redibujo inmediato (menos «app nativa»), binario de varios MB |
| **iced** | Rust Elm/MVU | 32.4k | 0.14.0 (07-dic-2025) | MIT | Arquitectura limpia, render nativo wgpu + fallback tiny-skia, buen aspecto, async de primera | Sigue experimental según su README, releases más espaciadas, menos widgets que egui |
| **Slint** | DSL `.slint` + Rust/C++/JS/Python | 25.2k | 1.19.1 (24-nov-2026) | GPLv3 / Royalty-free / comercial | Declarativo, live preview, Figma→Slint, pensado para bajo consumo, separa diseño de lógica | Licencia a revisar (desktop open source GPLv3 o royalty-free con atribución), ecosistema menor, otro lenguaje de UI |
| **Dioxus** | Rust tipo React | 40.3k | 0.7.12 (10-dic-2026) | Apache-2.0 | Fullstack/desktop/móvil/web, productividad alta, comunidad grande | Desktop usa webview del sistema (hereda parte del problema Tauri) o Blitz nativo aún experimental; compilación pesada |
| **Wails v3** | Go + webview | 37.5k | v3.2.0 (23-dic-2026) | MIT | Mucho más liviano/simple que Tauri, reutiliza HTML/CSS (ideal para maquetas Stitch), backend Go cómodo | Sigue siendo webview del sistema (WebKitGTK en Linux), no GPU nativa ni cero deps; habría que escribir backend Go |
| **Electrobun** | TypeScript/Zig/Rust/Go + Bun | 13.2k | v2.0.8 (01-dic-2026) | MIT | Bundles pequeños, arranque rápido, DX moderna, actualizaciones integradas | Runtime Bun + webview, proyecto más joven, menos rodaje que Wails |
| **Neutralinojs** | C++ + webview + JS | 8.7k | v6.11.0 (30-nov-2026) | desconocida (NOASSERTION) | Ligerísimo, sin Node embebido, API simple | Ecosistema pequeño, seguridad/capacidades más básicas, webview con inconsistencias |
| **Makepad** | Rust shader-first | 7.7k | sin release formal reciente | MIT | Muy rápido/visualmente potente, control total del render | Curva de aprendizaje empinada, docs/ecosistema chicos, API cambiante |
| **Flöem** | Rust reactivo (Lapce) | 4.4k | 0.3.0 (28-dic-2026) | MIT | Pensado para apps tipo editor/IDE, rendimiento y virtualización | 0.x recién salido, comunidad pequeña |
| **Xilem / Masonry** | Rust (Linebender) | 5.7k | 0.5.0 (03-dic-2026) | Apache-2.0 | Arquitectura moderna (Vello), buen futuro | Experimental, API en movimiento |
| **Blitz** | HTML/CSS nativo en Rust (Dioxus) | 4.7k | sin release formal | Apache-2.0 | Renderiza HTML/CSS sin webview, muy prometedor | Experimental, no es un navegador completo, aún no listo para producción |
| **Tauri** | Rust + webview | 114.4k | rama v3 alpha | Apache-2.0 | Ecosistema enorme, plugins, updater, seguridad, comunidad | WebKitGTK/WebView2, binario grande (~76 MB observado en el cliente anterior), más superficie y mantenimiento para una herramienta pequeña |

### Cómo leer esto

1. **No hay un «Tauri pero mejor» único**: hay que elegir eje.
   - **Menos RAM/binario y look nativo propio** → Blood `ui`, egui, iced, Slint.
   - **Seguir usando HTML/CSS (y diseños de Stitch) con menos peso que Tauri** → Wails v3 (Go) o Electrobun (Bun).
   - **UI declarativa con tooling y bajo consumo** → Slint.
   - **Rust reactivo fullstack/escritorio** → Dioxus (asumiendo webview o Blitz experimental).
2. **Para `chopux-blood` en particular**, una app de 5 pestañas + detalle + plan de sync no necesita un monstruo:
   - **Slint** es probablemente el mejor equilibrio «producto pulido / bajo consumo / diseño separado» si se acepta Rust + DSL y su licencia.
   - **egui** es el camino más rápido si se prioriza velocidad de desarrollo y se acepta estética tipo herramienta.
   - **Wails v3** es la opción más cómoda si se quiere aprovechar HTML/CSS y Go para el backend sin arrastrar Tauri.
   - **Blood `pkg/ui`** es la más coherente con la marca y el stack actual, pero hoy es apuesta experimental.
3. **No implementar aún**: la decisión de UI de escritorio queda pendiente de confirmación. La TUI + lanzador `.desktop` ya cubren el uso diario sin sumar runtime ni deps.

---

## 3. Checklist si se aprueba el spike Blood UI

1. Actualizar toolchain a Blood `0.0.26` en un worktree/entorno aparte (no tocar la rama `0.0.25` de `chopux-blood`).
2. Instalar Clang 19+ y `wgpu-native` v29 (o usar `BLOOD_CC` con prefijo permitido por el sandbox; verificar si 0.0.26 lo permite).
3. Escribir un probe de 2 pantallas con `ui.FakeShell` para tests headless primero.
4. Medir: tamaño del binario, `ldd`, VRAM en reposo, tiempo de arranque y fluidez al hacer scroll en 600 skills.
5. Comparar contra un prototipo mínimo en Slint/egui/Wails antes de decidir.

## Fuentes consultadas

- `blood guide ui`, README y `package.blood` de `pkg/ui` cacheado localmente (Blood `0.0.25`).
- Probe propio en `/tmp/opencode/blood-ui-probe.4HSjhn` + `/tmp/opencode/uiprobe`.
- GitHub API: `anomalyco/blood`, `gfx-rs/wgpu-native`, `wailsapp/wails`, `DioxusLabs/dioxus`, `slint-ui/slint`, `emilk/egui`, `iced-rs/iced`, `makepad/makepad`, `linebender/xilem`, `lapce/floem`, `DioxusLabs/blitz`, `blackboardsh/electrobun`, `neutralinojs/neutralinojs`, `tauri-apps/tauri`.
- README/LICENSE de `pkg/ui`, Wails, Slint, egui, iced, Dioxus y Electrobun.
