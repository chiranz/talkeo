//! The user's dictionary. Same rules as WordList.swift in the Mac app.

use regex::{Regex, RegexBuilder};

pub struct WordList {
    pub hints: Vec<String>,
    replacements: Vec<(Regex, String)>,
}

impl WordList {
    pub fn parse(file: &str) -> WordList {
        let mut hints = Vec::new();
        let mut pairs = Vec::new();
        // Notepad may put an invisible byte-order mark first.
        for line in file.trim_start_matches('\u{feff}').lines().map(str::trim) {
            if line.is_empty() || line.starts_with('#') {
                continue;
            }
            match line.split_once("=>") {
                None => hints.push(line.to_string()),
                Some((heard, _)) if heard.trim().is_empty() => {}
                Some((heard, wanted)) => pairs.push((heard.trim(), wanted.trim())),
            }
        }
        // Longer phrases first, so "next js app" wins over "next js".
        pairs.sort_by_key(|(heard, _)| std::cmp::Reverse(heard.chars().count()));
        let replacements = pairs
            .into_iter()
            .filter_map(|(heard, wanted)| {
                let words: Vec<String> = heard.split_whitespace().map(regex::escape).collect();
                let pattern = RegexBuilder::new(&words.join(r"\s+")).case_insensitive(true).build().ok()?;
                Some((pattern, wanted.to_string()))
            })
            .collect();
        WordList { hints, replacements }
    }

    /// Final clean-up before the text is inserted.
    pub fn polish(&self, raw: &str) -> String {
        let text = raw.trim();
        // The engine ends an unfinished sentence with "...".
        let text = text.strip_suffix("...").or(text.strip_suffix('…')).unwrap_or(text);
        let text = self.replacements.iter().fold(text.to_string(), |text, (heard, wanted)| replace(&text, heard, wanted));
        text.trim().to_string()
    }
}

/// Replaces whole words only.
fn replace(text: &str, heard: &Regex, wanted: &str) -> String {
    let mut result = String::new();
    let mut copied = 0;
    for found in heard.find_iter(text) {
        let before = text[..found.start()].chars().next_back();
        let after = text[found.end()..].chars().next();
        if [before, after].into_iter().flatten().any(char::is_alphanumeric) {
            continue;
        }
        result.push_str(&text[copied..found.start()]);
        result.push_str(wanted);
        copied = found.end();
    }
    result + &text[copied..]
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn dictionary() {
        let list = WordList::parse("\u{feff}# note\r\nDarjeeling\r\n\nnext js => Next.js\npostguzz=>Postgres\n");
        assert_eq!(list.hints, ["Darjeeling"]);
        assert_eq!(list.polish("Open the Next  JS app, check Postguzz."), "Open the Next.js app, check Postgres.");
        assert_eq!(list.polish("context jsx"), "context jsx", "only whole words are replaced");
    }

    #[test]
    fn replacement_text_is_literal() {
        assert_eq!(WordList::parse("price => $1\\2").polish("the price"), "the $1\\2");
    }

    #[test]
    fn unfinished_sentence_dots_are_removed() {
        assert_eq!(WordList::parse("").polish(" send the notes... "), "send the notes");
        assert_eq!(WordList::parse("").polish("Done."), "Done.");
    }
}
