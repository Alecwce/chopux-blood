# chopux-blood

Prototipo real en **Blood `0.0.25`** del motor de escaneo, parseo de *frontmatter* YAML y diagnóstico de conflictos de **Chopux** (`SKILL.md` multi-agente). Solo lectura.

## Qué incluye

- Escáner recursivo de directorios reales (`std.sys.Fs`) con pruebas aisladas en memoria (`provide { std.sys.MemFs }`).
- Parser seguro de frontmatter (`name` y `description`).
- Detector determinista de conflictos (`ok` / `revisar` / `critico`) con salida humana (`std.bytes.Bytes`) y `--json` (`@derive(std.Json)`).
- Benchmark lado a lado contra Rust `1.100.1` sobre `500` archivos `SKILL.md` (`bench/compare.sh`).

## Uso rápido

```bash
blood check
blood test
./bench/compare.sh

# Escanear tus carpetas reales (solo lectura)
./target/chopux-blood ~/.gemini/skills ~/.agents/skills
./target/chopux-blood --json ~/.gemini/skills ~/.agents/skills
```
