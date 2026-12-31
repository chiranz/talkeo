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
    let base = if cfg!(windows) {
        env::var_os("APPDATA").map(PathBuf::from)
    } else {
        env::var_os("XDG_CONFIG_HOME")
            .map(PathBuf::from)
            .or_else(|| Some(PathBuf::from(env::var_os("HOME")?).join(".config")))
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
    Ok(WordList::parse(&fs::read_to_string(dictionary_path()?)?))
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
