use crate::{Palette, QuantizedRgb, config::Target, paths::optional};
use std::collections::{BTreeMap, HashSet};
use std::fs::{self, OpenOptions};
use std::io::{self, Write};
use std::path::{Component, Path};

use super::Action;

fn color(palette: &Palette, role: &str) -> Option<QuantizedRgb> {
    match role {
        "background" => Some(palette.background),
        "foreground" => Some(palette.foreground),
        "accent" => Some(palette.accent),
        "editor.gutter" => Some(palette.editor.gutter),
        "editor.panel" => Some(palette.editor.panel),
        "editor.edge" => Some(palette.editor.edge),
        _ => match role.split_once('.')? {
            ("ansi", i) => palette.ansi.get(i.parse::<usize>().ok()?).copied(),
            ("desktop", key) => palette.desktop.get(key).copied(),
            _ => None,
        },
    }
}

fn render(mut template: &str, palette: &Palette) -> io::Result<String> {
    let mut output = String::with_capacity(template.len());
    while let Some((literal, token)) = template.split_once("@tyrian(") {
        let (role, rest) = token
            .split_once(")@")
            .ok_or_else(|| io::Error::other("unterminated color placeholder (expected ')@')"))?;
        let value = color(palette, role)
            .ok_or_else(|| io::Error::other(format!("unknown color role {role:?}")))?;
        output.push_str(literal);
        output.push_str(&String::from(value));
        template = rest;
    }
    output.push_str(template);
    Ok(output)
}

pub(super) struct RenderedTarget {
    name: String,
    target: Target,
    content: String,
}

/// Resolve every template before changing the selection or touching any output.
pub(super) fn prepare(
    targets: BTreeMap<String, Target>,
    palette: &Palette,
) -> io::Result<Vec<RenderedTarget>> {
    let mut paths = HashSet::new();
    let mut result = Vec::with_capacity(targets.len());
    for (name, target) in targets {
        let path = &target.path;
        let invalid = |message: &str| {
            io::Error::other(format!("target {name:?} ({}): {message}", path.display()))
        };
        if !path.is_absolute()
            || path.file_name().is_none()
            || path.components().any(|c| c == Component::ParentDir)
        {
            return Err(invalid("expected an absolute file path without '..'"));
        }
        if !paths.insert(path.clone()) {
            return Err(invalid("another target already uses this path"));
        }
        if let Some(argv) = &target.on_change
            && argv.first().is_none_or(String::is_empty)
        {
            return Err(invalid(
                "onChange needs an executable as its first argument",
            ));
        }
        let content = render(&target.text, palette).map_err(|e| invalid(&e.to_string()))?;
        result.push(RenderedTarget {
            name,
            target,
            content,
        });
    }
    Ok(result)
}

impl RenderedTarget {
    pub(super) fn install(self, replay: bool) -> io::Result<Option<Action>> {
        let path = &self.target.path;
        let changed = replace_if_changed(path, &self.content).map_err(|error| {
            io::Error::other(format!(
                "target {:?} ({}): {error}",
                self.name,
                path.display()
            ))
        })?;
        Ok(if changed || replay {
            self.target.on_change.map(|argv| Action::ReloadTarget {
                name: self.name,
                argv,
            })
        } else {
            None
        })
    }
}

// The temporary file is a sibling so rename is atomic even on a separate mount.
fn replace_if_changed(path: &Path, content: &str) -> io::Result<bool> {
    if let Some(metadata) = optional(fs::symlink_metadata(path))? {
        if !metadata.is_file() {
            return Err(io::Error::other(
                "destination must be a regular file owned by Tyrian",
            ));
        }
        if fs::read(path)? == content.as_bytes() {
            return Ok(false);
        }
    }
    let parent = path.parent().expect("validated target path");
    fs::create_dir_all(parent)?;
    let mut options = OpenOptions::new();
    options.write(true).create_new(true);
    #[cfg(unix)]
    std::os::unix::fs::OpenOptionsExt::mode(&mut options, 0o600);
    for attempt in 0u64.. {
        let temp = parent.join(format!(".tyrian-{}-{attempt}.tmp", std::process::id()));
        if temp == path {
            continue;
        }
        let mut file = match options.open(&temp) {
            Err(e) if e.kind() == io::ErrorKind::AlreadyExists => continue,
            result => result?,
        };
        let result = file
            .write_all(content.as_bytes())
            .and_then(|()| file.sync_all())
            .and_then(|()| fs::rename(&temp, path));
        if result.is_err() {
            let _ = fs::remove_file(temp);
        }
        return result.map(|()| true);
    }
    unreachable!()
}
