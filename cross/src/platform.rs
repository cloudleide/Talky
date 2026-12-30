//! What differs between Windows and Linux: reading keys, sending keys and the window in front.
use crate::keys::Key;

pub use imp::*;

/// Presses the paste shortcut in the app in front.
pub fn paste(shift: bool) {
    let keys: &[Key] = if shift { &[Key::LeftControl, Key::LeftShift, Key::V] } else { &[Key::LeftControl, Key::V] };
    keys.iter().for_each(|&key| send(key, true));
    keys.iter().rev().for_each(|&key| send(key, false));
}

#[cfg(windows)]
mod imp {
    use super::Key;
    use std::{ffi::c_void, mem, path::Path, process::Command, ptr, sync::{OnceLock, atomic::{AtomicBool, AtomicPtr, AtomicU64, Ordering::Relaxed}}, time::Instant};
    use windows_sys::Win32::{Foundation::{LPARAM, LRESULT, WPARAM}, Globalization::GetUserDefaultUILanguage, UI::{Input::KeyboardAndMouse::*, WindowsAndMessaging::*}};

    /// A recording runs, so Escape belongs to Talky.
    static WITHHOLD: AtomicBool = AtomicBool::new(false);
    /// An Escape press was withheld. Its repeats and its release are withheld too.
    static HELD: AtomicBool = AtomicBool::new(false);
    /// When the withheld press or its last repeat arrived, in milliseconds since `clock`.
    static PRESSED: AtomicU64 = AtomicU64::new(0);
    static HOOK: AtomicPtr<c_void> = AtomicPtr::new(ptr::null_mut());

    fn clock() -> u64 {
        static START: OnceLock<Instant> = OnceLock::new();
        START.get_or_init(Instant::now).elapsed().as_millis() as u64
    }

    /// Sees every key before the app in front does. Returning 1 keeps the key from it.
    unsafe extern "system" fn keyboard(code: i32, message: WPARAM, data: LPARAM) -> LRESULT {
        if code == HC_ACTION as i32 && unsafe { (*(data as *const KBDLLHOOKSTRUCT)).vkCode } == VK_ESCAPE as u32 {
            let pressed = message == WM_KEYDOWN as usize || message == WM_SYSKEYDOWN as usize;
            if pressed && (WITHHOLD.load(Relaxed) || HELD.load(Relaxed)) {
                HELD.store(true, Relaxed);
                PRESSED.store(clock(), Relaxed);
                return 1;
            }
            if !pressed && HELD.swap(false, Relaxed) {
                return 1;
            }
        }
        unsafe { CallNextHookEx(ptr::null_mut(), code, message, data) }
    }

    /// Keeps Escape from the app in front while a recording runs, so that discarding
    /// a dictation does not also cancel what that app is doing. The hook is set by
    /// the thread that runs `pump`, and only for as long as it is needed.
    pub fn withhold(on: bool) {
        WITHHOLD.store(on, Relaxed);
    }

    fn hook() {
        // A held key repeats. Silence means the release was missed.
        if HELD.load(Relaxed) && clock().saturating_sub(PRESSED.load(Relaxed)) > 2000 {
            HELD.store(false, Relaxed);
        }
        let (wanted, hook) = (WITHHOLD.load(Relaxed) || HELD.load(Relaxed), HOOK.load(Relaxed));
        if wanted && hook.is_null() {
            HOOK.store(unsafe { SetWindowsHookExW(WH_KEYBOARD_LL, Some(keyboard), ptr::null_mut(), 0) }, Relaxed);
        } else if !wanted && !hook.is_null() {
            unsafe { UnhookWindowsHookEx(hook) };
            HOOK.store(ptr::null_mut(), Relaxed);
        }
    }

    /// Sends an Escape that must stop at Talky and never reach the system.
    pub fn probe() -> Result<(), String> {
        let settle = || (0..4).for_each(|_| pump());
        withhold(true);
        settle();
        if HOOK.load(Relaxed).is_null() {
            return Err("the keyboard hook could not be set".into());
        }
        send(Key::Escape, true);
        settle();
        let (held, read, passed) = (HELD.load(Relaxed), down(Key::Escape), unsafe { GetAsyncKeyState(VK_ESCAPE as i32) < 0 });
        send(Key::Escape, false);
        settle();
        withhold(false);
        settle();
        let state = format!("held {held}, read {read}, passed on {passed}, still held {}, hook left {}", HELD.load(Relaxed), !HOOK.load(Relaxed).is_null());
        if state == "held true, read true, passed on false, still held false, hook left false" { Ok(()) } else { Err(format!("Escape was not withheld: {state}")) }
    }

    fn code(key: Key) -> u16 {
        match key {
            Key::RightControl => VK_RCONTROL,
            Key::RightShift => VK_RSHIFT,
            Key::RightAlt => VK_RMENU,
            Key::Pause => VK_PAUSE,
            Key::F9 => VK_F9,
            Key::Escape => VK_ESCAPE,
            Key::LeftControl => VK_LCONTROL,
            Key::LeftShift => VK_LSHIFT,
            Key::LeftAlt => VK_LMENU,
            Key::LeftSuper => VK_LWIN,
            Key::RightSuper => VK_RWIN,
            Key::V => VK_V,
        }
    }

    /// Why keys cannot be read or sent here, if so.
    pub fn limit() -> Option<&'static str> {
        None
    }

    /// True when Windows shows its own interface in German.
    pub fn german() -> bool {
        unsafe { GetUserDefaultUILanguage() & 0x3ff == 0x07 }
    }

    /// Polling needs no hook and no extra permission. A withheld Escape never reaches the state that is polled.
    pub fn down(key: Key) -> bool {
        unsafe { GetAsyncKeyState(code(key) as i32) < 0 || (key == Key::Escape && HELD.load(Relaxed)) }
    }

    pub fn send(key: Key, down: bool) {
        let extended = if matches!(key, Key::RightControl | Key::RightAlt) { KEYEVENTF_EXTENDEDKEY } else { 0 };
        let flags = extended | if down { 0 } else { KEYEVENTF_KEYUP };
        let input = INPUT { r#type: INPUT_KEYBOARD, Anonymous: INPUT_0 { ki: KEYBDINPUT { wVk: code(key), wScan: 0, dwFlags: flags, time: 0, dwExtraInfo: 0 } } };
        unsafe { SendInput(1, &input, mem::size_of::<INPUT>() as i32) };
    }

    /// The window in front, to paste only where the dictation was made.
    pub fn foreground() -> u64 {
        unsafe { GetForegroundWindow() as u64 }
    }

    /// Runs the message loop of the tray icon for a moment.
    pub fn pump() {
        hook();
        unsafe {
            let mut message: MSG = mem::zeroed();
            while PeekMessageW(&mut message, ptr::null_mut(), 0, 0, PM_REMOVE) != 0 {
                TranslateMessage(&message);
                DispatchMessageW(&message);
            }
            MsgWaitForMultipleObjects(0, ptr::null(), 0, 50, QS_ALLINPUT);
        }
    }

    pub fn open(path: &Path) {
        let _ = Command::new("explorer").arg(path).spawn();
    }
}

#[cfg(target_os = "linux")]
mod imp {
    use super::Key;
    use std::{env, path::Path, process::Command, sync::OnceLock, thread, time::Duration};
    use x11rb::{COPY_DEPTH_FROM_PARENT, CURRENT_TIME, connection::Connection, protocol::{Event, xproto::{AtomEnum, ConnectionExt, CreateWindowAux, EventMask, GrabMode, InputFocus, ModMask, WindowClass}, xtest::ConnectionExt as _}, rust_connection::RustConnection};

    struct Display {
        connection: RustConnection,
        root: u32,
        first: u8,
        /// Key symbols, `width` for each key code from `first` on.
        symbols: Vec<u32>,
        width: usize,
        active: u32,
    }

    fn connect() -> Option<Display> {
        let (connection, screen) = x11rb::connect(None).ok()?;
        let setup = connection.setup();
        let (root, first) = (setup.roots.get(screen)?.root, setup.min_keycode);
        let keyboard = connection.get_keyboard_mapping(first, setup.max_keycode - first + 1).ok()?.reply().ok()?;
        let active = connection.intern_atom(false, b"_NET_ACTIVE_WINDOW").ok()?.reply().ok()?.atom;
        Some(Display { connection, root, first, symbols: keyboard.keysyms, width: keyboard.keysyms_per_keycode.max(1) as usize, active })
    }

    fn display() -> Option<&'static Display> {
        static DISPLAY: OnceLock<Option<Display>> = OnceLock::new();
        DISPLAY.get_or_init(connect).as_ref()
    }

    /// A Wayland session hides the keyboard and the other apps from Talky, even through XWayland.
    fn wayland() -> bool {
        env::var_os("WAYLAND_DISPLAY").is_some() || env::var("XDG_SESSION_TYPE").is_ok_and(|kind| kind == "wayland")
    }

    /// Every key code that carries this key. Alt Gr has its own symbol on German layouts.
    fn codes(display: &Display, key: Key) -> Vec<u8> {
        let symbols: &[u32] = match key {
            Key::RightControl => &[0xffe4],
            Key::RightShift => &[0xffe2],
            Key::RightAlt => &[0xffea, 0xfe03],
            Key::Pause => &[0xff13],
            Key::F9 => &[0xffc6],
            Key::Escape => &[0xff1b],
            Key::LeftControl => &[0xffe3],
            Key::LeftShift => &[0xffe1],
            Key::LeftAlt => &[0xffe9],
            Key::LeftSuper => &[0xffeb],
            Key::RightSuper => &[0xffec],
            Key::V => &[0x76],
        };
        let rows = display.symbols.chunks(display.width).enumerate();
        rows.filter(|(_, row)| symbols.contains(&row[0])).map(|(index, _)| display.first + index as u8).collect()
    }

    /// Why keys cannot be read or sent here, if so.
    pub fn limit() -> Option<&'static str> {
        if wayland() {
            Some("Wayland: Taste und Einfügen gehen nicht. Aufnahme über dieses Menü, Text in der Zwischenablage.")
        } else if display().is_none() {
            Some("Kein X11-Display: Taste und Einfügen gehen nicht.")
        } else {
            None
        }
    }

    /// True when the session asks for German messages.
    pub fn german() -> bool {
        ["LANGUAGE", "LC_ALL", "LC_MESSAGES", "LANG"].iter().find_map(|name| env::var(name).ok().filter(|value| !value.is_empty())).is_some_and(|value| value.starts_with("de"))
    }

    /// Keeps Escape from the app in front while a recording runs, so that discarding
    /// a dictation does not also cancel what that app is doing. A press that began
    /// under the grab stays with Talky until its release, even once the grab is lifted.
    pub fn withhold(on: bool) {
        let Some(display) = display().filter(|_| !wayland()) else { return };
        for code in codes(display, Key::Escape) {
            let _ = if on {
                display.connection.grab_key(false, display.root, ModMask::ANY, code, GrabMode::ASYNC, GrabMode::ASYNC).map(drop)
            } else {
                display.connection.ungrab_key(code, display.root, ModMask::ANY).map(drop)
            };
        }
        let _ = display.connection.flush();
        // The grabbed presses arrive here as events. They are read through the keyboard state instead.
        while let Ok(Some(_)) = display.connection.poll_for_event() {}
    }

    /// Checks with a second client that a withheld Escape stays away from the window in front.
    pub fn probe() -> Result<(), String> {
        let failed = |error: &dyn std::fmt::Display| format!("Escape probe: {error}");
        let (other, screen) = x11rb::connect(None).map_err(|error| failed(&error))?;
        let (root, window) = (other.setup().roots[screen].root, other.generate_id().map_err(|error| failed(&error))?);
        let look = CreateWindowAux::new().override_redirect(1).event_mask(EventMask::KEY_PRESS);
        let made = other.create_window(COPY_DEPTH_FROM_PARENT, window, root, 0, 0, 10, 10, 0, WindowClass::INPUT_OUTPUT, 0, &look).map(drop)
            .and_then(|()| other.map_window(window).map(drop)).and_then(|()| other.flush());
        made.map_err(|error| failed(&error))?;
        // The window takes a moment to appear, and it cannot have the keyboard before that.
        let focused = (0..30).any(|_| {
            thread::sleep(Duration::from_millis(100));
            let _ = other.set_input_focus(InputFocus::POINTER_ROOT, window, CURRENT_TIME).map(drop).and_then(|()| other.flush());
            other.get_input_focus().ok().and_then(|request| request.reply().ok()).is_some_and(|reply| reply.focus == window)
        });
        if !focused {
            return Err(failed(&"the probe window did not get the keyboard"));
        }
        // Presses Escape and counts how often the focused window hears of it, and whether Talky read it.
        let press = || {
            send(Key::Escape, true);
            thread::sleep(Duration::from_millis(150));
            let read = down(Key::Escape);
            send(Key::Escape, false);
            thread::sleep(Duration::from_millis(150));
            let mut heard = 0;
            while let Ok(Some(event)) = other.poll_for_event() {
                heard += usize::from(matches!(event, Event::KeyPress(_)));
            }
            (read, heard)
        };
        // Without the grab the window must hear the key, or the probe proves nothing. A busy server may need a moment.
        let free = (0..5).map(|_| press()).find(|result| result.1 > 0).unwrap_or((false, 0));
        withhold(true);
        let withheld = press();
        withhold(false);
        let after = press();
        if (free, withheld, after) == ((true, 1), (true, 0), (true, 1)) { Ok(()) } else { Err(format!("Escape was not withheld: read and heard {free:?} without the grab, {withheld:?} with it, {after:?} after it")) }
    }

    /// Polling the keyboard state needs no grab, so the key to hold still reaches the app in front.
    pub fn down(key: Key) -> bool {
        let Some(display) = display().filter(|_| !wayland()) else { return false };
        let Some(pressed) = display.connection.query_keymap().ok().and_then(|request| request.reply().ok()) else { return false };
        codes(display, key).iter().any(|&code| pressed.keys[code as usize / 8] >> (code % 8) & 1 == 1)
    }

    pub fn send(key: Key, down: bool) {
        let Some(display) = display().filter(|_| !wayland()) else { return };
        if let Some(&code) = codes(display, key).first() {
            let _ = display.connection.xtest_fake_input(if down { 2 } else { 3 }, code, 0, display.root, 0, 0, 0);
            let _ = display.connection.flush();
        }
    }

    /// The window in front, to paste only where the dictation was made.
    pub fn foreground() -> u64 {
        let Some(display) = display() else { return 0 };
        let window = display.connection.get_property(false, display.root, display.active, AtomEnum::WINDOW, 0, 1).ok().and_then(|request| request.reply().ok());
        window.and_then(|reply| reply.value32()?.next()).unwrap_or(0) as u64
    }

    /// The tray icon runs on its own thread here.
    pub fn pump() {
        thread::sleep(Duration::from_millis(50));
    }

    pub fn open(path: &Path) {
        let _ = Command::new("xdg-open").arg(path).spawn();
    }
}

// The Mac has its own app. This only lets the shared code build and test there.
#[cfg(not(any(windows, target_os = "linux")))]
mod imp {
    use super::Key;
    use std::{path::Path, thread, time::Duration};

    pub fn limit() -> Option<&'static str> {
        Some("Diese Ausgabe läuft nur unter Windows und Linux.")
    }
    pub fn down(_: Key) -> bool {
        false
    }
    pub fn german() -> bool {
        true
    }
    pub fn send(_: Key, _: bool) {}
    pub fn withhold(_: bool) {}
    pub fn probe() -> Result<(), String> {
        Ok(())
    }
    pub fn foreground() -> u64 {
        0
    }
    pub fn pump() {
        thread::sleep(Duration::from_millis(50));
    }
    pub fn open(_: &Path) {}
}
