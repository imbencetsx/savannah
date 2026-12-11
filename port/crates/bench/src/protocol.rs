//! The bench's words, as Bench.swift says them: one JSON object a line in,
//! one a line out, one request a connection. The errors are its errors to
//! the letter, so a probe that reads one reads the same thing here.

use std::sync::mpsc::Sender;
use std::time::Duration;

use serde_json::{Map, Value, json};

pub type Request = Map<String, Value>;

/// A line that never ends is not a request.
pub const MAX_REQUEST: usize = 4_000_000;
pub const TOKEN_REQUIRED: &str = "Bench token required or expired — copy it in Settings › About › Developer";

pub fn error(text: impl Into<String>) -> Value {
    json!({ "error": text.into() })
}

pub fn verb(request: &Request) -> &str {
    request.get("do").and_then(Value::as_str).unwrap_or("")
}

/// The line as a request, or the answer that says why it isn't one.
pub fn parse(line: &[u8]) -> Result<Request, Value> {
    match serde_json::from_slice::<Value>(line) {
        Ok(Value::Object(request)) => Ok(request),
        _ => Err(error("not a JSON object")),
    }
}

/// How long a request may take before the bench answers for it: a page
/// that never replies to a script would otherwise hold the bench.
pub fn patience(request: &Request) -> Duration {
    let number = |key: &str, default: f64| request.get(key).and_then(Value::as_f64).unwrap_or(default);
    let seconds = match verb(request) {
        "wait" => number("seconds", 30.0) + 5.0,
        "import-file" => number("timeout", 120.0),
        _ => 25.0,
    };
    // A day is longer than any probe; past it, the number is a mistake.
    Duration::from_secs_f64(seconds.clamp(0.0, 86_400.0))
}

pub fn no_answer(patience: Duration) -> Value {
    error(format!("no answer within {} s", patience.as_secs_f64().trunc() as i64))
}

/// A test run needs no token; any other needs this run's, compared in
/// constant time: how long a wrong guess takes says nothing about how much
/// of it was right.
pub fn authorized(request: &Request, token: Option<&str>, testing: bool) -> bool {
    if testing {
        return true;
    }
    let (Some(token), Some(given)) = (token, request.get("token").and_then(Value::as_str)) else {
        return false;
    };
    let (expected, offered) = (token.as_bytes(), given.as_bytes());
    if expected.len() != offered.len() {
        return false;
    }
    expected.iter().zip(offered).fold(0u8, |d, (a, b)| d | (a ^ b)) == 0
}

/// The answer as the line the Mac writes: Foundation's JSON, which escapes
/// every `/` (a `/` only ever appears inside a string in JSON), then a newline.
pub fn encode(answer: &Value) -> Vec<u8> {
    let text = serde_json::to_string(answer).unwrap_or_else(|_| "{\"error\":\"unwritable answer\"}".into());
    let mut out = text.replace('/', "\\/").into_bytes();
    out.push(b'\n');
    out
}

/// The one answer a request gets, from whichever thread has it. A second
/// is dropped, as Bench.swift drops it.
#[derive(Debug)]
pub struct Reply(Option<Sender<Value>>);

impl Reply {
    pub fn new(to: Sender<Value>) -> Self {
        Reply(Some(to))
    }
    pub fn give(mut self, answer: Value) {
        if let Some(to) = self.0.take() {
            let _ = to.send(answer);
        }
    }
}

/// A request on its way to the browser's thread.
#[derive(Debug)]
pub struct Job {
    pub request: Request,
    pub reply: Reply,
}

#[cfg(test)]
mod tests {
    use super::*;

    fn req(v: Value) -> Request {
        v.as_object().cloned().unwrap()
    }

    #[test]
    fn a_line_must_be_an_object() {
        assert!(parse(br#"{"do":"tabs"}"#).is_ok());
        assert_eq!(parse(b"[1]").unwrap_err(), json!({"error": "not a JSON object"}));
        assert_eq!(parse(b"tabs").unwrap_err(), json!({"error": "not a JSON object"}));
    }

    #[test]
    fn patience_is_the_macs() {
        assert_eq!(patience(&req(json!({"do": "open"}))), Duration::from_secs(25));
        assert_eq!(patience(&req(json!({"do": "wait"}))), Duration::from_secs(35));
        assert_eq!(patience(&req(json!({"do": "wait", "seconds": 2.5}))), Duration::from_secs_f64(7.5));
        assert_eq!(patience(&req(json!({"do": "import-file"}))), Duration::from_secs(120));
        assert_eq!(no_answer(Duration::from_secs_f64(7.5)), json!({"error": "no answer within 7 s"}));
    }

    #[test]
    fn the_token_is_asked_for_outside_test_runs() {
        let r = req(json!({"do": "tabs", "token": "abc"}));
        assert!(authorized(&r, None, true));
        assert!(authorized(&r, Some("abc"), false));
        assert!(!authorized(&r, Some("abd"), false));
        assert!(!authorized(&r, Some("abcd"), false));
        assert!(!authorized(&r, None, false));
        assert!(!authorized(&req(json!({"do": "tabs"})), Some("abc"), false));
    }

    /// SearchTests/BenchAuthorizationTests.swift, assertion for assertion.
    #[test]
    fn commands_need_the_current_token() {
        let (token, next) = (crate::random::hex(32).unwrap(), crate::random::hex(32).unwrap());
        assert_eq!(token.len(), 64);
        assert_ne!(token, next);
        assert!(!authorized(&req(json!({})), Some(&token), false));
        assert!(!authorized(&req(json!({"token": 1})), Some(&token), false));
        assert!(!authorized(&req(json!({"token": token})), Some(&next), false));
        assert!(!authorized(&req(json!({"token": token})), None, false));
        assert!(!authorized(&req(json!({"token": token[..63]})), Some(&token), false), "a shorter guess");
        assert!(!authorized(&req(json!({"token": format!("{token}0")})), Some(&token), false), "a longer one");
        assert!(authorized(&req(json!({"token": token})), Some(&token), false));
    }

    #[test]
    fn test_worlds_need_no_token() {
        assert!(authorized(&req(json!({})), None, true));
    }

    #[test]
    fn answers_are_written_as_foundation_writes_them() {
        assert_eq!(encode(&json!({"url": "https://a.b/c"})), b"{\"url\":\"https:\\/\\/a.b\\/c\"}\n".to_vec());
        let back: Value = serde_json::from_slice(&encode(&json!({"url": "a/b"}))).unwrap();
        assert_eq!(back, json!({"url": "a/b"}));
    }

    #[test]
    fn a_reply_is_given_once() {
        let (tx, rx) = std::sync::mpsc::channel();
        Reply::new(tx).give(json!({"ok": true}));
        assert_eq!(rx.recv().unwrap(), json!({"ok": true}));
        assert!(rx.recv().is_err());
    }
}
