use fancy_regex::{NoExpand, Regex, escape};
use serde::{Deserialize, Serialize};

/// A word Talky should spell this way, with the spellings it replaces.
#[derive(Serialize, Deserialize, Clone, PartialEq, Debug)]
pub struct Term {
    pub word: String,
    #[serde(default)]
    pub heard: Vec<String>,
}

fn bare(word: &str) -> &str {
    word.trim_matches(|c: char| !c.is_alphanumeric())
}

/// Applies the dictionary: known mishearings first, then the casing of listed words.
/// Unlike the Mac app it leaves near misses alone, because it has no spell checker to ask.
pub fn correct(text: &str, terms: &[Term]) -> String {
    let mut text = text.to_string();
    for term in terms {
        for heard in term.heard.iter().filter(|heard| !heard.trim().is_empty()) {
            let pattern = format!(r"(?i)(?<![\p{{L}}\p{{N}}]){}(?![\p{{L}}\p{{N}}])", escape(heard));
            if let Ok(pattern) = Regex::new(&pattern) {
                text = pattern.replace_all(&text, NoExpand(&term.word)).into_owned();
            }
        }
    }
    let cased = |word: &str| {
        let lower = word.to_lowercase();
        terms.iter().map(|term| term.word.as_str()).find(|term| word.chars().count() >= 4 && *term != word && *term != lower && term.to_lowercase() == lower)
    };
    text.split(' ').map(|token| {
        let word = bare(token);
        cased(word).map_or(token.to_string(), |term| token.replace(word, term))
    }).collect::<Vec<_>>().join(" ")
}

/// Levenshtein distance.
pub fn distance(a: &str, b: &str) -> usize {
    let (a, b): (Vec<char>, Vec<char>) = (a.chars().collect(), b.chars().collect());
    let mut row: Vec<usize> = (0..=b.len()).collect();
    for (i, x) in a.iter().enumerate() {
        let mut diagonal = row[0];
        row[0] = i + 1;
        for (j, y) in b.iter().enumerate() {
            let next = (row[j] + 1).min(row[j + 1] + 1).min(diagonal + usize::from(x != y));
            diagonal = row[j + 1];
            row[j + 1] = next;
        }
    }
    row[b.len()]
}

/// Short word runs that differ between a dictation and its edited version.
/// Text typed after the dictation is ignored. A port of `Lexicon.changes`.
pub fn changes(old: &[&str], new: &[&str]) -> Vec<(String, String)> {
    if old.is_empty() || old.len() > 300 {
        return Vec::new();
    }
    let new = &new[..new.len().min(old.len() + 30)];
    // Longest common subsequence of the two suffixes starting at i and j.
    let mut common = vec![vec![0usize; new.len() + 1]; old.len() + 1];
    for i in (0..old.len()).rev() {
        for j in (0..new.len()).rev() {
            common[i][j] = if old[i] == new[j] { common[i + 1][j + 1] + 1 } else { common[i + 1][j].max(common[i][j + 1]) };
        }
    }
    let mut pairs = Vec::new();
    let mut flush = |removed: &mut Vec<&str>, added: &mut Vec<&str>| {
        let (heard, word) = (bare(&removed.join(" ")).to_string(), bare(&added.join(" ")).to_string());
        if (1..=3).contains(&removed.len()) && (1..=3).contains(&added.len()) && heard != word {
            pairs.push((heard, word));
        }
        removed.clear();
        added.clear();
    };
    let (mut removed, mut added, mut i, mut j) = (Vec::new(), Vec::new(), 0, 0);
    while i < old.len() && j < new.len() {
        if old[i] == new[j] {
            flush(&mut removed, &mut added);
            (i, j) = (i + 1, j + 1);
        } else if common[i + 1][j] >= common[i][j + 1] {
            removed.push(old[i]);
            i += 1;
        } else {
            added.push(new[j]);
            j += 1;
        }
    }
    // The end of the dictation changed. Whatever follows may be new typing,
    // so take the few words that come closest to what was removed.
    removed.extend(&old[i..]);
    let rest: Vec<&str> = added.iter().chain(&new[j..]).copied().collect();
    let target = bare(&removed.join(" ")).to_lowercase();
    let gap = |count: usize| distance(&target, &bare(&rest[..count.min(rest.len())].join(" ")).to_lowercase());
    let count = (1..=3).min_by_key(|&count| gap(count)).unwrap_or(0).min(rest.len());
    added = rest[..count].to_vec();
    flush(&mut removed, &mut added);
    pairs
}

/// The run of up to three words that a corrected word most likely replaces.
fn closest(words: &[&str], word: &str) -> Option<String> {
    let lower = word.to_lowercase();
    let gap = |heard: &String| distance(&heard.to_lowercase(), &lower);
    (1..=3).flat_map(|count| words.windows(count)).map(|run| bare(&run.join(" ")).to_string())
        .filter(|heard| (1..=heard.chars().count().max(lower.chars().count())).contains(&(gap(heard) * 2))).min_by_key(gap)
}

/// Drops the words that a mishearing and its correction share at either end.
fn trim(heard: &str, word: &str) -> Option<(String, String)> {
    let (heard, word): (Vec<&str>, Vec<&str>) = (heard.split(' ').collect(), word.split(' ').collect());
    let shortest = heard.len().min(word.len());
    let head = (0..shortest).take_while(|&index| heard[index] == word[index]).count();
    let tail = (0..shortest - head).take_while(|&index| heard[heard.len() - 1 - index] == word[word.len() - 1 - index]).count();
    let (heard, word) = (bare(&heard[head..heard.len() - tail].join(" ")).to_string(), bare(&word[head..word.len() - tail].join(" ")).to_string());
    (word.chars().count() >= 3 && !heard.is_empty() && heard.to_lowercase() != word.to_lowercase()).then_some((heard, word))
}

/// What a corrected copy of a dictation teaches, as pairs of the old and the
/// new spelling. The copy may be the whole text, a part of it or only the
/// corrected word. There is no spell checker to ask here, so within a longer
/// text only names and terms count: words with a capital letter or a digit.
pub fn lessons(dictation: &str, copy: &str) -> Vec<(String, String)> {
    let (old, new): (Vec<&str>, Vec<&str>) = (dictation.split_whitespace().collect(), copy.split_whitespace().collect());
    let named = |word: &str| word.chars().any(|c| c.is_uppercase() || c.is_numeric());
    let pairs: Vec<_> = changes(&old, &new).into_iter().filter(|(_, word)| named(word)).filter_map(|(heard, word)| {
        // A partial copy pairs the word with its neighbours as well.
        trim(&closest(&heard.split(' ').collect::<Vec<_>>(), &word).unwrap_or(heard), &word)
    }).collect();
    if !pairs.is_empty() || !(1..=3).contains(&new.len()) {
        return pairs;
    }
    let word = bare(&new.join(" ")).to_string();
    closest(&old, &word).and_then(|heard| trim(&heard, &word)).into_iter().collect()
}

/// Adds a mishearing to the word it belongs to. True if the word is new to the dictionary.
pub fn add(terms: &mut Vec<Term>, word: &str, heard: &str) -> bool {
    if let Some(term) = terms.iter_mut().find(|term| term.word == word) {
        if !term.heard.iter().any(|known| known.to_lowercase() == heard.to_lowercase()) {
            term.heard.push(heard.into());
        }
        return false;
    }
    terms.insert(0, Term { word: word.into(), heard: vec![heard.into()] });
    true
}

#[cfg(test)]
mod tests {
    use super::*;

    // The learning cases of checkLexicon() in Sources/Talky/main.swift.
    #[test]
    fn learns() {
        let words = |text: &'static str| text.split_whitespace().collect::<Vec<_>>();
        assert!(distance("Wodley", "Wodlei") == 1 && distance("", "abc") == 3);
        let old = words("Ich nutze Talkie, jeden Tag bei Cloud lay.");
        let edited = changes(&old, &words("Ich nutze Talky, jeden Tag bei Cloudlei. Und noch mehr Text"));
        assert_eq!(edited, [("Talkie".to_string(), "Talky".to_string()), ("Cloud lay".to_string(), "Cloudlei".to_string())]);
        assert!(changes(&old, &[old.clone(), words("weiter getippt")].concat()).is_empty() && changes(&old, &[]).is_empty());

        // The whole text, a part of it and the corrected word alone teach the same.
        let said = "Ich sage Hallo zu Rike und nutze Talkie jeden Tag.";
        let lesson = [("Rike".to_string(), "Ryke".to_string())];
        assert_eq!(lessons(said, "Ich sage Hallo zu Ryke und nutze Talkie jeden Tag."), lesson);
        assert_eq!(lessons(said, "Ryke und nutze"), lesson);
        assert_eq!(lessons(said, "zu Ryke"), lesson);
        assert_eq!(lessons(said, "Ryke"), lesson);
        assert_eq!(lessons("Hallo Rike", "Ryke"), lesson);
        assert_eq!(lessons(said, "talky"), [("Talkie".to_string(), "talky".to_string())]);
        // Rewording, unrelated text and an unchanged copy teach nothing.
        assert!(lessons(said, "Ich sage Hallo zu Rike und brauche Talkie jeden Tag.").is_empty());
        assert!(lessons(said, "Etwas ganz anderes").is_empty() && lessons(said, said).is_empty() && lessons(said, "").is_empty() && lessons("", "Ryke").is_empty());

        let mut terms = vec![Term { word: "Talky".into(), heard: vec!["Talkie".into()] }];
        assert!(add(&mut terms, "Ryke", "Rike") && !add(&mut terms, "Talky", "Torky") && !add(&mut terms, "Talky", "talkie"));
        assert!(terms[0].word == "Ryke" && terms[1].heard == ["Talkie", "Torky"]);
    }

    // The replacement cases of checkLexicon() in Sources/Talky/main.swift.
    #[test]
    fn corrects() {
        let term = |word: &str, heard: &[&str]| Term { word: word.into(), heard: heard.iter().map(|&heard| heard.into()).collect() };
        let terms = [term("Talky", &["Talkie", "Torky"]), term("Cloudlei", &["Cloud lay"])];
        assert_eq!(correct("Das ist talkie, oder Torky? Cloud Lay und Talkies.", &terms), "Das ist Talky, oder Talky? Cloudlei und Talkies.");
        assert_eq!(correct("Kein Treffer hier.", &[]), "Kein Treffer hier.");
        assert_eq!(correct("Mit TALKY und cloudlei, nicht mit Talk.", &terms), "Mit Talky und Cloudlei, nicht mit Talk.");
        assert_eq!(correct("Preis: $1", &[term("$1", &["ein Dollar"])]), "Preis: $1");
    }
}
