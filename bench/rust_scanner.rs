use std::{
    collections::{BTreeMap, BTreeSet, HashSet},
    convert::TryInto,
    env,
    fmt::Write,
    fs,
    io::{self, Read},
    os::unix::fs::{MetadataExt, OpenOptionsExt},
    path::{Path, PathBuf},
};

const MAX_DEPTH: usize = 6;
const MAX_FILES: usize = 5000;
const MAX_SKILL_BYTES: u64 = 1048576;

// FIPS 180-4, section 6.2. All word additions are modulo 2^32.
fn sha256(bytes: &[u8]) -> String {
    const K: [u32; 64] = [
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4,
        0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe,
        0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f,
        0x4a7484aa, 0x5cb0a9dc, 0x76f988da, 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7,
        0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc,
        0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
        0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070, 0x19a4c116,
        0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
        0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7,
        0xc67178f2,
    ];
    let mut state: [u32; 8] = [
        0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab,
        0x5be0cd19,
    ];
    let chunks = bytes.chunks_exact(64);
    let rem = chunks.remainder();
    let mut tail = [0u8; 128];
    let end = if rem.len() < 56 { 64 } else { 128 };
    tail[..rem.len()].copy_from_slice(rem);
    tail[rem.len()] = 128;
    tail[end - 8..end].copy_from_slice(&(bytes.len() as u64 * 8).to_be_bytes());
    for block in chunks.chain(tail[..end].chunks_exact(64)) {
        let mut w = [0u32; 64];
        for (slot, b) in w.iter_mut().zip(block.chunks_exact(4)) {
            *slot = u32::from_be_bytes(b.try_into().unwrap());
        }
        for i in 16..64 {
            let x = w[i - 15];
            let y = w[i - 2];
            let s0 = x.rotate_right(7) ^ x.rotate_right(18) ^ (x >> 3);
            let s1 = y.rotate_right(17) ^ y.rotate_right(19) ^ (y >> 10);
            w[i] = w[i - 16]
                .wrapping_add(s0)
                .wrapping_add(w[i - 7])
                .wrapping_add(s1);
        }
        let mut v = state;
        for i in 0..64 {
            let [a, b, c, d, e, f, g, h] = v;
            let s1 = e.rotate_right(6) ^ e.rotate_right(11) ^ e.rotate_right(25);
            let s0 = a.rotate_right(2) ^ a.rotate_right(13) ^ a.rotate_right(22);
            let t1 = h
                .wrapping_add(s1)
                .wrapping_add((e & f) ^ (!e & g))
                .wrapping_add(K[i])
                .wrapping_add(w[i]);
            let t2 = s0.wrapping_add((a & b) ^ (a & c) ^ (b & c));
            v = [t1.wrapping_add(t2), a, b, c, d.wrapping_add(t1), e, f, g];
        }
        for (s, x) in state.iter_mut().zip(v) {
            *s = s.wrapping_add(x);
        }
    }
    let mut hex = String::with_capacity(64);
    for word in state {
        write!(hex, "{:08x}", word).unwrap();
    }
    hex
}

#[derive(Default)]
struct Meta {
    name: String,
    description: String,
    globs: String,
    always_apply: String,
    source: Option<&'static str>,
}
impl Meta {
    fn restrict(&mut self, source: &'static str) {
        if self.source != Some("frontmatter") {
            self.source = Some(source)
        }
    }
    fn mode(&self) -> &'static str {
        if self.source.is_some() {
            "user-invoked"
        } else {
            "model-invoked"
        }
    }
}

fn scalar(s: &str) -> String {
    let mut chars = s.chars().peekable();
    let quote = match chars.next() {
        Some(q @ ('\'' | '"')) => q,
        _ => {
            for (i, _) in s.match_indices('#') {
                if i == 0 || matches!(s.as_bytes()[i - 1], b' ' | b'\t') {
                    return s[..i].trim().into();
                }
            }
            return s.into();
        }
    };
    let mut out = String::new();
    while let Some(c) = chars.next() {
        if c == quote {
            if c == '\'' && chars.peek() == Some(&c) {
                chars.next();
            } else {
                return out;
            }
        } else if c == '\\' && quote == '"' {
            match chars.peek() {
                Some('n') => out.push('\n'),
                Some('t') => out.push('\t'),
                Some('r') => out.push('\r'),
                Some('"' | '\\') => out.push(*chars.peek().unwrap()),
                _ => {
                    out.push(c);
                    continue;
                }
            }
            chars.next();
            continue;
        }
        out.push(c);
    }
    s.into()
}
fn indent(s: &str) -> usize {
    s.len() - s.trim_start_matches([' ', '\t']).len()
}
fn block(lines: &[&str], i: &mut usize, level: usize, style: &str) -> String {
    let (mut width, mut blanks, mut deeper) = (0, 0, false);
    let mut out = String::new();
    while *i < lines.len() {
        let line = lines[*i];
        let spaces = indent(line);
        if spaces == line.len() {
            blanks += 1;
            *i += 1;
            continue;
        }
        if spaces <= level || spaces < width {
            break;
        }
        if width == 0 {
            width = spaces
        } else if style.starts_with('>') && !deeper && spaces == width {
            if blanks == 0 {
                out.push(' ')
            }
        } else {
            out.push('\n')
        }
        out.push_str(&"\n".repeat(blanks));
        blanks = 0;
        deeper = spaces > width;
        out.push_str(&line[width..]);
        *i += 1;
    }
    if width > 0 && !style.ends_with('-') {
        out.push('\n')
    }
    if style.ends_with('+') {
        out.push_str(&"\n".repeat(blanks))
    }
    out
}
fn fields(lines: &[&str], side: bool, m: &mut Meta) {
    let (mut section, mut child, mut i) = ("", 0, 0);
    while i < lines.len() {
        let line = lines[i];
        i += 1;
        let level = indent(line);
        if line.trim().starts_with('#') || level == line.len() {
            continue;
        }
        if level == 0 {
            section = "";
            child = 0
        } else {
            if section.is_empty() {
                continue;
            }
            if child == 0 {
                child = level
            }
            if child != level {
                continue;
            }
        }
        let Some((k, r)) = line.split_once(':') else {
            continue;
        };
        let key = k.trim();
        let raw = r.trim();
        let mut v = scalar(raw);
        if level == 0 && v.is_empty() && (key == "policy" || side && key == "interface") {
            section = key;
            continue;
        }
        if raw.starts_with(['|', '>']) && v.len() <= 2 {
            v = block(lines, &mut i, level, &v)
        }
        if section == "interface" {
            if key == "short_description" && m.description.is_empty() {
                m.description = v
            }
            continue;
        }
        if matches!(
            key,
            "allow_implicit_invocation" | "allow-implicit-invocation"
        ) && v == "false"
        {
            m.restrict(if side { "openai-yaml" } else { "frontmatter" })
        }
        if side || level > 0 {
            continue;
        }
        match key {
            "name" => m.name = v,
            "description" => m.description = v,
            "globs" => m.globs = v,
            "alwaysApply" | "always_apply" if v == "true" || v == "false" => m.always_apply = v,
            "disable-model-invocation"
            | "disable_model_invocation"
            | "user-invoked"
            | "user_invoked"
                if v == "true" =>
            {
                m.restrict("frontmatter")
            }
            _ => {}
        }
    }
}
fn lines(raw: &str) -> impl Iterator<Item = &str> {
    raw.strip_prefix('\u{feff}')
        .unwrap_or(raw)
        .split_terminator('\n')
        .map(|s| s.strip_suffix('\r').unwrap_or(s))
}
fn parse(raw: &str) -> Meta {
    let mut m = Meta::default();
    let mut heading = false;
    let mut iter = lines(raw).peekable();
    if iter.peek().map(|s| s.trim()) == Some("---") {
        iter.next();
        let mut yaml = Vec::new();
        for line in iter.by_ref() {
            if indent(line) == 0 && matches!(line.trim(), "---" | "...") {
                fields(&yaml, false, &mut m);
                return m;
            }
            yaml.push(line)
        }
        m.description = "---".into();
        return m;
    }
    for line in iter {
        let t = line.trim();
        if let Some(h) = t.strip_prefix("# ") {
            if !heading && h.trim().starts_with('/') {
                m.restrict("slash-heading")
            }
            heading = true
        } else if !t.is_empty() && m.description.is_empty() {
            m.description = t.into()
        }
        if heading && !m.description.is_empty() {
            break;
        }
    }
    m
}

const FAMILIES: [(&str, &str); 9] = [
    (".agents", "global"),
    (".claude", "claude-code"),
    (".cursor", "cursor"),
    (".codex", "codex"),
    (".codeium/windsurf", "windsurf"),
    (".windsurf", "windsurf"),
    (".config/amp", "amp"),
    (".gemini", "antigravity"),
    (".config/opencode", "opencode"),
];
fn agent(path: &str) -> String {
    let full = format!("/{}/", path);
    for (dir, name) in FAMILIES {
        if full.contains(&format!("/{}/", dir)) {
            return name.into();
        }
    }
    let mut parts = path.rsplit('/').filter(|p| !p.is_empty());
    let last = parts.next().unwrap_or(path);
    if matches!(last, "skills" | "rules" | "agents" | "plugins") {
        if let Some(parent) = parts.next() {
            return format!("{}/{}", parent, last);
        }
    }
    last.into()
}
fn ignored(n: &str) -> bool {
    matches!(
        n,
        ".git"
            | ".hg"
            | ".svn"
            | ".venv"
            | ".cache"
            | ".blood"
            | ".next"
            | ".astro"
            | "node_modules"
            | "target"
            | "dist"
            | "build"
            | "__pycache__"
            | "assets"
            | "scripts"
            | "references"
            | "sidecars"
            | "hooks"
            | "lib"
            | "policies"
    )
}
fn standalone(n: &str) -> bool {
    n.ends_with(".mdc")
        || n.ends_with(".md")
            && !matches!(
                n.to_lowercase().as_str(),
                "readme.md"
                    | "changelog.md"
                    | "license.md"
                    | "contributing.md"
                    | "code_of_conduct.md"
                    | "security.md"
                    | "agents.md"
                    | "claude.md"
                    | "todo.md"
                    | "notes.md"
            )
}
struct Source {
    path: String,
    id: String,
    hash: String,
    text: String,
}
struct Skill {
    meta: Meta,
    agent: String,
    path: String,
    id: String,
    hash: String,
    format: &'static str,
}
#[derive(Default)]
struct Scan {
    entries: usize,
    skills: Vec<Skill>,
    issues: Vec<String>,
    roots: HashSet<PathBuf>,
    agents: BTreeSet<String>,
}

fn quote(s: &str) -> String {
    let mut out = String::with_capacity(s.len() + 2);
    out.push('"');
    for c in s.chars() {
        match c {
            '"' | '\\' => {
                out.push('\\');
                out.push(c)
            }
            '\0'..='\x1f' => write!(out, "\\u{:04x}", c as u32).unwrap(),
            _ => out.push(c),
        }
    }
    out.push('"');
    out
}
fn array(items: &[String]) -> String {
    format!("[{}]", items.join(","))
}
fn strings(items: &BTreeSet<&str>) -> String {
    array(&items.iter().map(|s| quote(s)).collect::<Vec<_>>())
}
// Values are already encoded JSON fragments or primitive numbers/booleans.
macro_rules! object {
    ($($key:ident: $val:expr),+ $(,)?) => {{
        let mut out = String::from("{");
        $(write!(out,concat!("\"",stringify!($key),"\":{},"),$val).unwrap();)+
        out.pop();
        out.push('}');
        out
    }}
}

fn optional(base: &Path, relative: &str) -> bool {
    let mut p = base.to_owned();
    for part in relative.split('/') {
        p.push(part);
        match p.metadata() {
            Ok(st) if st.is_dir() => (),
            Err(e) if e.kind() == io::ErrorKind::NotFound => return p.symlink_metadata().is_ok(),
            _ => return true,
        }
    }
    true
}

impl Scan {
    fn issue(&mut self, kind: &str, path: &Path, detail: &str) {
        self.issues.push(object!(
            kind: quote(kind),
            path: quote(&path.to_string_lossy()),
            detail: quote(detail),
        ))
    }
    fn load(&mut self, file: &Path) -> io::Result<Option<Source>> {
        let path = file.canonicalize()?;
        let mut options = fs::OpenOptions::new();
        // O_NONBLOCK on Linux x86-64 prevents blocking on a FIFO named SKILL.md.
        #[cfg(target_os = "linux")]
        options.custom_flags(0o4000);
        let fd = options.read(true).open(&path)?;
        let st = fd.metadata()?;
        if !st.is_file() {
            self.issue("not_file", &path, "Expected a regular file");
            return Ok(None);
        }
        let mut buf = Vec::new();
        if st.len() <= MAX_SKILL_BYTES {
            buf.reserve(st.len() as usize);
            fd.take(MAX_SKILL_BYTES + 1).read_to_end(&mut buf)?;
        }
        if st.len() > MAX_SKILL_BYTES || buf.len() as u64 > MAX_SKILL_BYTES {
            self.issue("too_large", &path, "File exceeds 1048576 bytes");
            return Ok(None);
        }
        let hash = sha256(&buf);
        let Ok(text) = String::from_utf8(buf) else {
            self.issue("malformed", &path, "Invalid UTF-8");
            return Ok(None);
        };
        Ok(Some(Source {
            path: path.to_string_lossy().into_owned(),
            id: format!("id:{}:0:{}", st.dev(), st.ino()),
            hash,
            text,
        }))
    }
    fn process(&mut self, dir: &Path, leaf: &str, agent: &str) {
        let file = dir.join(leaf);
        let src = match self.load(&file) {
            Ok(Some(s)) => s,
            Ok(None) => return,
            Err(_) => {
                self.issue("io", &file, "Cannot resolve or open file");
                return;
            }
        };
        let mut meta = parse(&src.text);
        let format = if leaf == "SKILL.md" {
            if optional(dir, "agents/openai.yaml") {
                let side = dir.join("agents/openai.yaml");
                match self.load(&side) {
                    Ok(Some(y)) => fields(&lines(&y.text).collect::<Vec<_>>(), true, &mut meta),
                    Ok(None) => (),
                    Err(_) => self.issue("io", &side, "Cannot read policy"),
                }
            }
            "SKILL.md"
        } else if leaf.ends_with(".mdc") {
            "mdc"
        } else {
            "md"
        };
        if meta.name.is_empty() {
            meta.name = if leaf == "SKILL.md" {
                dir.file_name()
                    .unwrap_or_default()
                    .to_string_lossy()
                    .into_owned()
            } else {
                leaf[..leaf.len() - format.len() - 1].into()
            }
        }
        self.skills.push(Skill {
            meta,
            format,
            agent: agent.into(),
            path: src.path,
            id: src.id,
            hash: src.hash,
        })
    }
    fn walk(&mut self, dir: &Path, agent: &str, depth: usize, visited: &mut HashSet<PathBuf>) {
        if !visited.insert(dir.into()) {
            return;
        }
        let Ok(mut entries) = fs::read_dir(dir).and_then(|it| it.collect::<io::Result<Vec<_>>>())
        else {
            self.issue("io", dir, "Cannot list directory");
            return;
        };
        // Fs.list returns names in lexical order, including before the entry limit.
        entries.sort_by_cached_key(|entry| entry.file_name());
        for entry in &entries {
            if self.entries >= MAX_FILES {
                self.issue("max_files", dir, "Entry limit reached");
                self.entries = MAX_FILES + 1;
                return;
            }
            self.entries += 1;
            if entry.file_name() == "SKILL.md" {
                self.process(dir, "SKILL.md", agent);
                return;
            }
        }
        for entry in entries {
            let name = entry.file_name();
            let n = &*name.to_string_lossy();
            if ignored(n) {
                continue;
            }
            let Ok(kind) = entry.file_type() else {
                self.issue("io", &entry.path(), "Cannot stat entry");
                continue;
            };
            if kind.is_dir() || kind.is_symlink() {
                if self.entries > MAX_FILES {
                    return;
                }
                let child = entry.path();
                let path = match child.canonicalize() {
                    Ok(p) => p,
                    Err(e) => {
                        let detail = if e.kind() == io::ErrorKind::NotFound {
                            "Cannot stat entry"
                        } else {
                            "Cannot resolve entry"
                        };
                        self.issue("io", &child, detail);
                        continue;
                    }
                };
                if visited.contains(&path) {
                    continue;
                }
                let Ok(st) = path.metadata() else {
                    self.issue("io", &child, "Cannot stat entry");
                    continue;
                };
                if st.is_dir() {
                    if depth >= MAX_DEPTH {
                        self.issue("max_depth", &child, "Depth limit reached")
                    } else {
                        self.walk(&path, agent, depth + 1, visited)
                    }
                    continue;
                }
            }
            if standalone(n) {
                self.process(dir, n, agent)
            }
        }
    }
    fn root(&mut self, path: &Path, label: String) {
        let p = match path.canonicalize() {
            Ok(p) => p,
            Err(e) => {
                let detail = if e.kind() == io::ErrorKind::NotFound {
                    "Cannot stat root"
                } else {
                    "Cannot resolve root"
                };
                self.issue("io", path, detail);
                return;
            }
        };
        if self.roots.contains(&p) {
            return;
        }
        let Ok(st) = p.metadata() else {
            self.issue("io", path, "Cannot stat root");
            return;
        };
        if !st.is_dir() {
            self.issue("not_dir", path, "Expected a directory");
            return;
        }
        self.roots.insert(p.clone());
        self.agents.insert(label.clone());
        self.walk(&p, &label, 0, &mut HashSet::new());
    }
}
impl Skill {
    fn json(&self) -> String {
        let m = &self.meta;
        object!(
            name: quote(&m.name),
            description: quote(&m.description),
            agent: quote(&self.agent),
            path: quote(&self.path),
            format: quote(self.format),
            invocation_mode: quote(m.mode()),
            invocation_source: quote(m.source.unwrap_or("default")),
            globs: quote(&m.globs),
            always_apply: quote(&m.always_apply),
            content_sha256: quote(&self.hash),
            physical_id: quote(&self.id),
        )
    }
}
fn distinct<'a>(group: &[&'a Skill], field: fn(&Skill) -> &str) -> BTreeSet<&'a str> {
    group.iter().map(|s| field(s)).collect()
}
impl Scan {
    fn report(&self, details: bool) -> String {
        let mut by_name = BTreeMap::<&str, Vec<&Skill>>::new();
        let mut by_hash = BTreeMap::<&str, Vec<&Skill>>::new();
        let mut users = 0;
        let mut skills = Vec::new();
        for s in &self.skills {
            by_name.entry(&s.meta.name).or_default().push(s);
            by_hash.entry(&s.hash).or_default().push(s);
            if s.meta.source.is_some() {
                users += 1
            }
            if details {
                skills.push(s.json())
            }
        }
        let mut conflicts = Vec::new();
        let mut shared = Vec::new();
        let (mut diverged, mut mismatches) = (0, 0);
        for (name, g) in &by_name {
            let copies = distinct(g, |s| &s.id).len();
            let agents = distinct(g, |s| &s.agent);
            let paths = distinct(g, |s| &s.path);
            let modes = distinct(g, |s| s.meta.mode());
            let hashes = distinct(g, |s| &s.hash);
            if copies > 1 {
                let drift = hashes.len() > 1;
                let mismatch = modes.len() > 1;
                if drift {
                    diverged += 1
                }
                if mismatch {
                    mismatches += 1
                }
                conflicts.push(object!(
                    name: quote(name),
                    status: quote(if drift{"diverged"}else{"identical_copy"}),
                    drift: drift,
                    unique_hashes: hashes.len(),
                    hashes: strings(&hashes),
                    invocation_mismatch: mismatch,
                    invocation_modes: strings(&modes),
                    copies: copies,
                    extra: copies-1,
                    severity: quote(if drift||copies>2{"critico"}else{"revisar"}),
                    agents: strings(&agents),
                    paths: strings(&paths),
                ));
            } else if agents.len() > 1 {
                shared.push(object!(
                    name: quote(name),
                    agents: strings(&agents),
                    paths: strings(&paths),
                ));
            }
        }
        let mut duplicates = Vec::new();
        for (hash, g) in by_hash {
            if g.len() < 2 {
                continue;
            }
            let names = distinct(&g, |s| &s.meta.name);
            if names.len() > 1 {
                duplicates.push(object!(
                    content_sha256: quote(hash),
                    names: strings(&names),
                    agents: strings(&distinct(&g,|s|&s.agent)),
                    paths: strings(&distinct(&g,|s|&s.path)),
                ));
            }
        }
        object!(
            schema_version: 1,
            diff: "null",
            cache_hits: 0,
            cache_misses: 0,
            engine: quote("chopux-rust-std"),
            discovered_agents: strings(&self.agents.iter().map(String::as_str).collect()),
            roots_scanned: self.roots.len(),
            skills_found: self.skills.len(),
            skills: array(&skills),
            unique_names: by_name.len(),
            conflicts_count: conflicts.len(),
            conflicts: array(&conflicts),
            shared_count: shared.len(),
            shared: array(&shared),
            diverged_count: diverged,
            identical_copies_count: conflicts.len()-diverged,
            content_duplicates_count: duplicates.len(),
            content_duplicates: array(&duplicates),
            user_invoked_count: users,
            model_invoked_count: self.skills.len()-users,
            invocation_mismatches_count: mismatches,
            issues_count: self.issues.len(),
            issues: array(&self.issues),
        )
    }
}
fn main() {
    let (mut details, mut auto, mut local, mut options) = (false, false, true, true);
    let mut roots = Vec::new();
    for arg in env::args().skip(1) {
        if options {
            match arg.as_str() {
                "--" => options = false,
                "--json" => (),
                "--skills" => details = true,
                "--auto" => auto = true,
                "--no-local" => local = false,
                _ if arg.starts_with('-') => std::process::exit(2),
                _ => roots.push((PathBuf::from(&arg), agent(&arg))),
            }
        } else {
            roots.push((PathBuf::from(&arg), agent(&arg)))
        }
    }
    let mut scan = Scan::default();
    if auto || roots.is_empty() {
        let mut probe = |base: &Path, rel: &str, label: String| {
            if !optional(base, rel) {
                return;
            }
            let p = base.join(rel);
            match p.metadata() {
                Ok(st) if st.is_dir() => roots.push((p, label)),
                Ok(_) => scan.issue("not_dir", &p, "Expected a directory"),
                Err(_) => scan.issue("io", &p, "Cannot inspect root"),
            }
        };
        if let Some(home) = env::var_os("HOME") {
            for rel in [
                ".agents/skills",
                ".claude/skills",
                ".claude/agents",
                ".cursor/skills",
                ".cursor/rules",
                ".cursor/agents",
                ".codex/skills",
                ".codex/agents",
                ".codeium/windsurf/memories",
                ".windsurf/rules",
                ".config/amp/skills",
                ".gemini/skills",
                ".gemini/antigravity-cli/skills",
                ".gemini/config/plugins",
                ".config/opencode/skills",
                ".config/opencode/agents",
            ] {
                probe(Path::new(&home), rel, agent(rel))
            }
        }
        if local {
            if let Ok(cwd) = env::current_dir() {
                for rel in ["skills", ".skills"] {
                    probe(&cwd, rel, "local".into())
                }
            }
        }
    }
    for (path, label) in roots {
        scan.root(&path, label);
        if scan.entries > MAX_FILES {
            break;
        }
    }
    println!("{}", scan.report(details))
}
