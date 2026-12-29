use std::collections::BTreeMap;
use std::env;
use std::fs;
use std::path::Path;

fn strip_quotes(s: &str) -> &str {
    let t = s.trim();
    if t.len() >= 2 && ((t.starts_with('"') && t.ends_with('"')) || (t.starts_with('\'') && t.ends_with('\''))) {
        &t[1..t.len() - 1]
    } else {
        t
    }
}

fn parse_frontmatter(raw: &str) -> (String, String) {
    let mut lines = raw.lines();
    if lines.next().map(str::trim) != Some("---") {
        return (String::new(), String::new());
    }
    let mut name = String::new();
    let mut desc = String::new();
    for line in lines {
        let t = line.trim();
        if t == "---" {
            break;
        }
        if let Some(rest) = t.strip_prefix("name:") {
            name = strip_quotes(rest).to_string();
        } else if let Some(rest) = t.strip_prefix("description:") {
            desc = strip_quotes(rest).to_string();
        }
    }
    (name, desc)
}

fn agent_label(root: &str) -> String {
    Path::new(root)
        .file_name()
        .map(|s| s.to_string_lossy().into_owned())
        .unwrap_or_else(|| root.to_string())
}

fn main() {
    let args: Vec<String> = env::args().skip(1).collect();
    let mut roots = Vec::new();
    for a in args {
        if a != "--json" {
            roots.push(a);
        }
    }
    let mut skills_found: u64 = 0;
    let mut groups: BTreeMap<String, Vec<String>> = BTreeMap::new();
    for root in &roots {
        let Ok(entries) = fs::read_dir(root) else { continue };
        let label = agent_label(root);
        for entry in entries.flatten() {
            let skill_file = entry.path().join("SKILL.md");
            if skill_file.exists() {
                let Ok(content) = fs::read_to_string(&skill_file) else { continue };
                let (name, _) = parse_frontmatter(&content);
                let final_name = if name.is_empty() {
                    entry.file_name().to_string_lossy().into_owned()
                } else {
                    name
                };
                groups.entry(final_name).or_default().push(label.clone());
                skills_found += 1;
            }
        }
    }
    let mut conflicts = Vec::new();
    for (name, agents) in &groups {
        let copies = agents.len() as u64;
        if copies > 1 {
            let extra = copies - 1;
            let sev = if extra == 1 { "revisar" } else { "critico" };
            conflicts.push(format!("[{sev}] {name} (copies={copies}, extra={extra})"));
        }
    }
    println!(
        "chopux-rust-bench 0.1.0 (Rust 1.100.1)\nroots={} skills={} unique={} conflicts={}",
        roots.len(),
        skills_found,
        groups.len(),
        conflicts.len()
    );
    for line in conflicts {
        println!("{line}");
    }
}
