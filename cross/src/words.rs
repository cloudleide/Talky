//! The interface is written in German. This table gives the English for every text it shows.
use crate::platform;
use std::sync::atomic::{AtomicBool, Ordering::Relaxed};

static ENGLISH: AtomicBool = AtomicBool::new(false);

/// German, then English. `{}` stands for a value that `fill` puts in.
const TABLE: &[(&str, &str)] = &[
    ("Automatisch", "Automatic"),
    ("Deutsch", "German"),
    ("Englisch", "English"),
    ("Französisch", "French"),
    ("Spanisch", "Spanish"),
    ("Italienisch", "Italian"),
    ("Mit Strg+V einfügen", "Paste with Ctrl+V"),
    ("Mit Strg+Umschalt+V einfügen (Terminal)", "Paste with Ctrl+Shift+V (terminal)"),
    ("Nur in die Zwischenablage legen", "Only put it on the clipboard"),
    ("Zwischenablage nicht verfügbar", "The clipboard is not available"),
    ("Nicht eingefügt. Der Text liegt in der Zwischenablage.", "Not pasted. The text is on the clipboard."),
    ("Einstellungen nicht gespeichert: {}", "Settings not saved: {}"),
    ("Zuerst ein Modell laden: Menü „Modell“", "Download a model first: menu “Model”"),
    ("Der Text liegt in der Zwischenablage.", "The text is on the clipboard."),
    ("Kopiert", "Copied"),
    ("Verlauf leer", "History is empty"),
    ("Keine Korrektur erkannt. Das korrigierte Wort kopieren und noch einmal wählen.", "No correction found. Copy the corrected word and choose this again."),
    ("Gelernt: {}", "Learned: {}"),
    ("{} statt {}", "{} instead of {}"),
    ("Vergessen", "Forgotten"),
    ("„{}“ wieder vergessen", "Forget “{}” again"),
    ("config.json ist fehlerhaft und wird nicht überschrieben: {}", "config.json has an error and is not overwritten: {}"),
    ("Nimmt auf. Zum Beenden die Taste drücken.", "Recording. Press the key to finish."),
    ("Nimmt auf …", "Recording …"),
    ("Transkribiere …", "Transcribing …"),
    ("Lade {} … {} %", "Downloading {} … {} %"),
    ("Bereit. Aufnahme über dieses Menü.", "Ready. Record from this menu."),
    ("Bereit. {} halten und sprechen.", "Ready. Hold {} and speak."),
    ("Aufnahme beenden", "Stop recording"),
    ("Aufnahme starten", "Start recording"),
    ("Letztes Diktat kopieren", "Copy last dictation"),
    ("Korrektur aus Zwischenablage lernen", "Learn correction from clipboard"),
    ("Verlauf", "History"),
    ("Verlauf speichern", "Keep history"),
    ("Verlauf löschen", "Clear history"),
    ("Modell", "Model"),
    ("Download abbrechen", "Cancel download"),
    ("Modellordner öffnen", "Open models folder"),
    ("{} laden ({} MB)", "Download {} ({} MB)"),
    ("{} ist bereit", "{} is ready"),
    ("Sprache", "Language"),
    ("Oberfläche", "Interface"),
    ("Taste", "Key"),
    ("Einfügen", "Paste"),
    ("Zwischenablage wiederherstellen", "Restore the clipboard"),
    ("Stil", "Style"),
    ("Füllwörter weglassen (Cohere Transcribe 2)", "Leave out filler words (Cohere Transcribe 2)"),
    ("Listen und Korrekturen erkennen", "Recognize lists and corrections"),
    ("Einstellungsdatei öffnen", "Open settings file"),
    ("Talky beenden", "Quit Talky"),
    ("Talky nimmt auf", "Talky is recording"),
    ("Mikrofon nicht verfügbar", "Microphone not available"),
    ("Mikrofon nicht verfügbar: {}", "Microphone not available: {}"),
    ("Kein Mikrofon gefunden", "No microphone found"),
    ("Mikrofonformat {} wird nicht unterstützt", "Microphone format {} is not supported"),
    ("Download nicht verfügbar: {}", "The download is not available: {}"),
    ("Download abgebrochen.", "The download was cancelled."),
    ("Download unterbrochen: {}", "The download was interrupted: {}"),
    ("Download unvollständig oder beschädigt.", "The download is incomplete or damaged."),
    ("Wie gesprochen", "As spoken"),
    ("Förmlich", "Formal"),
    ("Locker", "Casual"),
    ("Sehr locker", "Very casual"),
    ("Rechte Strg-Taste", "Right Ctrl"),
    ("Rechte Umschalttaste", "Right Shift"),
    ("Rechte Alt-Taste (Alt Gr)", "Right Alt (Alt Gr)"),
    ("Wayland: Taste und Einfügen gehen nicht. Aufnahme über dieses Menü, Text in der Zwischenablage.", "Wayland: the key and pasting do not work. Record from this menu, the text is on the clipboard."),
    ("Kein X11-Display: Taste und Einfügen gehen nicht.", "No X11 display: the key and pasting do not work."),
    ("Kein Mikrofonsignal", "No signal from the microphone"),
    ("Keine Sprache erkannt", "No speech recognized"),
];

/// Chooses the language: "de", "en", or anything else to follow the system.
pub fn set(interface: &str) {
    ENGLISH.store(match interface {
        "de" => false,
        "en" => true,
        _ => !platform::german(),
    }, Relaxed);
}

/// The text in the chosen language. Text that is not in the table, such as a model's name, stays as it is.
pub fn tr(text: &str) -> &str {
    if !ENGLISH.load(Relaxed) {
        return text;
    }
    TABLE.iter().find(|row| row.0 == text).map_or(text, |row| row.1)
}

/// A text with its values put in place of each `{}`, in order.
pub fn fill(text: &str, values: &[&str]) -> String {
    values.iter().fold(tr(text).to_string(), |text, value| text.replacen("{}", value, 1))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn translates() {
        // German is the default, so the other tests read the menu as written.
        assert_eq!((tr("Verlauf"), fill("Lade {} … {} %", &["Whisper", "5"])), ("Verlauf", "Lade Whisper … 5 %".to_string()));
        assert!(TABLE.iter().all(|row| row.0.matches("{}").count() == row.1.matches("{}").count() && !row.1.is_empty()));
        let mut keys: Vec<_> = TABLE.iter().map(|row| row.0).collect();
        keys.sort();
        keys.dedup();
        assert_eq!(keys.len(), TABLE.len());
    }
}
