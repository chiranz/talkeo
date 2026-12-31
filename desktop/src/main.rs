//! TinyFlow for Windows and Linux: hold a key, talk, let go, and the text is pasted where the cursor is.

#[cfg(not(target_os = "macos"))]
mod app;
mod config;
mod hotkey;
#[cfg(not(target_os = "macos"))]
mod keyboard;
#[cfg(not(target_os = "macos"))]
mod microphone;
mod resample;
mod speech;
#[cfg(target_os = "linux")]
mod wayland;
mod words;

pub type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;

const HELP: &str = "\
tinyflow                      start voice typing
tinyflow --key NAME           start, and remember this key: right-ctrl, f8, f9 or scroll-lock
tinyflow transcribe FILE.wav  print what is said in a recording";

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    let result = match args[..] {
        // The app menus start it with --window, which only matters for errors, below.
        [] | ["--window"] => run(),
        ["--key", name] => config::save_key(name).and_then(|()| run()),
        ["transcribe", file] => transcribe(file),
        _ => {
            println!("{HELP}");
            return;
        }
    };
    if let Err(error) = result {
        eprintln!("tinyflow: {error}");
        if args == ["--window"] {
            // Otherwise the window closes before the error can be read.
            println!("Press Enter to close.");
            let _ = std::io::stdin().read_line(&mut String::new());
        }
        std::process::exit(1);
    }
}

#[cfg(not(target_os = "macos"))]
fn run() -> Result<()> {
    app::run()
}

#[cfg(target_os = "macos")]
fn run() -> Result<()> {
    Err("on the Mac, use the app: build/TinyFlow.app".into())
}

fn transcribe(file: &str) -> Result<()> {
    let models = speech::load_models()?;
    let words = config::word_list()?;
    println!("{}", words.polish(&speech::transcribe_file(models, file, &words)?));
    Ok(())
}
