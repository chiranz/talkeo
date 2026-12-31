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
                // An apostrophe can be straight or curly, depending on where the line was typed.
                let words: Vec<String> =
                    heard.split_whitespace().map(|word| regex::escape(word).replace(['\'', '’'], "['’]")).collect();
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
        self.replace(text).trim().to_string()
    }

    /// In one pass, so that a rule never changes what another one wrote.
    fn replace(&self, text: &str) -> String {
        let mut result = String::new();
        let mut copied = 0;
        // The first of equals wins, which is the longest phrase.
        while let Some((start, end, wanted)) = self
            .replacements
            .iter()
            .filter_map(|(heard, wanted)| find_words(text, heard, copied).map(|(start, end)| (start, end, wanted)))
            .min_by_key(|&(start, ..)| start)
        {
            result.push_str(&text[copied..start]);
            result.push_str(wanted);
            copied = end;
        }
        result + &text[copied..]
    }
}

/// The first place at or after `from` where the pattern matches whole words.
fn find_words(text: &str, pattern: &Regex, mut from: usize) -> Option<(usize, usize)> {
    while let Some(found) = pattern.find_at(text, from) {
        let before = text[..found.start()].chars().next_back();
        let after = text[found.end()..].chars().next();
        if ![before, after].into_iter().flatten().any(char::is_alphanumeric) {
            return Some((found.start(), found.end()));
        }
        from = found.start() + text[found.start()..].chars().next()?.len_utf8();
    }
    None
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
    fn rules_do_not_change_each_others_text() {
        let list = WordList::parse("next js => Next.js\njs => JavaScript\nc plus plus => C++\nc => C++\ngpt four => GPT-4\ngpt => GPT-4");
        assert_eq!(list.polish("the next js app in js"), "the Next.js app in JavaScript");
        assert_eq!(list.polish("c plus plus and gpt four"), "C++ and GPT-4");
        assert_eq!(list.polish("gpt fourteen"), "GPT-4 fourteen", "the shorter rule still counts");
    }

    #[test]
    fn apostrophes_can_be_straight_or_curly() {
        assert_eq!(WordList::parse("cloud’s => Claude's").polish("cloud's idea"), "Claude's idea");
        assert_eq!(WordList::parse("cloud's => Claude's").polish("cloud’s idea"), "Claude's idea");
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
