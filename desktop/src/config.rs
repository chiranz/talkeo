//! Two small text files the user can edit: the dictionary and the dictation key.

use std::path::PathBuf;
use std::{env, fs};

use crate::Result;
use crate::words::WordList;

pub const KEYS: [&str; 4] = ["right-ctrl", "f8", "f9", "scroll-lock"];

const STARTER_DICTIONARY: &str = "\
# One entry per line. A plain line is a word to listen for; \"heard => wanted\" is a replacement.
TypeScript
next js => Next.js
";

pub fn folder() -> Result<PathBuf> {
    // An empty one counts as not set, or the settings would end up in whatever folder this was started from.
    let variable = |name| env::var_os(name).filter(|value| !value.is_empty()).map(PathBuf::from);
    let base = if cfg!(windows) {
        variable("APPDATA")
    } else {
        variable("XDG_CONFIG_HOME").or_else(|| Some(variable("HOME")?.join(".config")))
    };
    let folder = base.ok_or("no home folder found for the settings")?.join("tinyflow");
    fs::create_dir_all(&folder)?;
    Ok(folder)
}

pub fn dictionary_path() -> Result<PathBuf> {
    let path = folder()?.join("dictionary.txt");
    if !path.exists() {
        fs::write(&path, STARTER_DICTIONARY)?;
    }
    Ok(path)
}

pub fn word_list() -> Result<WordList> {
    let path = dictionary_path()?;
    let file = fs::read(&path).map_err(|error| format!("cannot read {}: {error}", path.display()))?;
    let text = String::from_utf8(file).map_err(|_| format!("{} is not saved as UTF-8", path.display()))?;
    Ok(WordList::parse(&text))
}

/// A dictionary that cannot be read must not cost anyone a dictation.
#[cfg_attr(target_os = "macos", allow(dead_code))]
pub fn word_list_or_empty() -> WordList {
    word_list().unwrap_or_else(|error| {
        eprintln!("tinyflow: {error}. Carrying on without the dictionary");
        WordList::parse("")
    })
}

pub fn save_key(name: &str) -> Result<()> {
    check(name)?;
    Ok(fs::write(folder()?.join("key.txt"), name)?)
}

#[cfg_attr(target_os = "macos", allow(dead_code))]
pub fn key() -> Result<String> {
    let path = folder()?.join("key.txt");
    let name = if path.exists() { fs::read_to_string(path)?.trim().to_string() } else { KEYS[0].to_string() };
    check(&name)?;
    Ok(name)
}

fn check(name: &str) -> Result<()> {
    if KEYS.contains(&name) { Ok(()) } else { Err(format!("unknown key \"{name}\"; choose one of: {}", KEYS.join(", ")).into()) }
}
