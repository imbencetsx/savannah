//! What the bench's words do (Bench.swift's `handle`), for the verbs a bare
//! browser can answer. Each runs on the browser's own thread; the answer
//! goes back through the job's `Reply`, later for the ones that wait on a
//! page. A verb not yet ported answers "unknown", as the Mac answers a
//! word it doesn't know, so a probe that needs it fails saying so.

use std::cell::RefCell;
use std::rc::Rc;

use serde_json::{Map, Value, json};

use crate::protocol::{self, Job, Reply};

/// The browser as the bench sees it. Tabs are named by their full id;
/// the bench finds them by a lowercase prefix of it.
pub trait Browser: 'static {
    /// A `SEARCH_PROBE` run, which has nobody's tabs in it.
    fn testing(&self) -> bool;
    /// Every tab's id, in the window's order.
    fn tab_ids(&self) -> Vec<String>;
    /// What the bench says of a tab: only what the port knows of it.
    fn describe(&self, id: &str) -> Map<String, Value>;
    /// Opened by the bench, and so the bench's to close.
    fn bench_tab(&self, id: &str) -> bool;
    fn private_tab(&self, id: &str) -> bool;
    /// Not loading, and somewhere.
    fn settled(&self, id: &str) -> bool;
    fn failure(&self, id: &str) -> Option<String>;
    /// A new bench tab at `url`; `room`: false leaves it out of every
    /// window. Answers its id.
    fn open(&mut self, url: &str, private: bool, room: bool) -> String;
    fn go(&mut self, id: &str, url: &str);
    fn close(&mut self, id: &str);
    /// The script's value as JSON, in the page's world or the browser's own.
    fn evaluate(&self, id: &str, js: &str, own_world: bool, done: Box<dyn FnOnce(Result<Value, String>)>);
    /// `then`, on this thread, `seconds` from now; never before returning.
    fn later(&self, seconds: f64, then: Box<dyn FnOnce()>);
    /// The app ends as it does for you.
    fn quit(&self);
}

/// The answer to one job, now or later.
pub fn dispatch<B: Browser>(browser: &Rc<RefCell<B>>, job: Job) {
    let Job { request, reply } = job;
    let text = |key: &str| request.get(key).and_then(Value::as_str).map(str::to_owned);
    let flag = |key: &str| request.get(key).and_then(Value::as_bool);
    let testing = browser.borrow().testing();

    // The tab a request names, among the ones the bench opened itself;
    // a test run has nobody's tabs, so there any tab answers.
    let find = || -> Option<String> {
        let wanted = text("id")?.to_lowercase();
        if wanted.is_empty() {
            return None;
        }
        let b = browser.borrow();
        b.tab_ids().into_iter().find(|id| (testing || b.bench_tab(id)) && id.to_lowercase().starts_with(&wanted))
    };
    let missing = || protocol::error(format!("no tab “{}” — see tabs", text("id").unwrap_or_default()));
    let url = || text("url").and_then(|u| savannah_address::typed::url_from(&u));

    match protocol::verb(&request) {
        "tabs" => {
            // A private tab is nobody's business but yours: a test run has
            // none of yours, so there every tab is listed.
            let b = browser.borrow();
            let tabs: Vec<Value> =
                b.tab_ids().iter().filter(|id| testing || !b.private_tab(id)).map(|id| Value::Object(b.describe(id))).collect();
            reply.give(json!({ "tabs": tabs }));
        }
        "open" => {
            let Some(url) = url() else { return reply.give(protocol::error("open needs a url")) };
            let private = flag("private") == Some(true);
            if private && !testing {
                return reply.give(protocol::error("open private only works on a --test run"));
            }
            let id = browser.borrow_mut().open(&url, private, flag("room") != Some(false));
            reply.give(Value::Object(browser.borrow().describe(&id)));
        }
        "go" => {
            let Some(id) = find() else { return reply.give(missing()) };
            let Some(url) = url() else { return reply.give(protocol::error("go needs a url")) };
            browser.borrow_mut().go(&id, &url);
            reply.give(Value::Object(browser.borrow().describe(&id)));
        }
        "close" => {
            if text("id").as_deref() == Some("all") {
                let mine: Vec<String> = {
                    let b = browser.borrow();
                    b.tab_ids().into_iter().filter(|id| b.bench_tab(id)).collect()
                };
                for id in &mine {
                    browser.borrow_mut().close(id);
                }
                return reply.give(json!({ "closed": mine.len() }));
            }
            let Some(id) = find() else { return reply.give(missing()) };
            if !browser.borrow().bench_tab(&id) {
                return reply.give(protocol::error("not a bench tab — only tabs the bench opened can be closed from here"));
            }
            browser.borrow_mut().close(&id);
            reply.give(json!({ "closed": 1 }));
        }
        "wait" => {
            let Some(id) = find() else { return reply.give(missing()) };
            let seconds = request.get("seconds").and_then(Value::as_f64).unwrap_or(20.0);
            let limit = std::time::Instant::now() + std::time::Duration::from_secs_f64(seconds.clamp(0.0, 86_400.0));
            wait(browser.clone(), id, limit, reply);
        }
        "text" => {
            let Some(id) = find() else { return reply.give(missing()) };
            let again = browser.clone();
            let tab = id.clone();
            browser.borrow().evaluate(
                &id,
                "document.body ? document.body.innerText : ''",
                false,
                Box::new(move |value| {
                    let value = match value {
                        Ok(value) => value,
                        Err(error) => return reply.give(protocol::error(error)),
                    };
                    let mut text = value.as_str().unwrap_or("").to_owned();
                    let cut = text.chars().count() > 120_000;
                    if cut {
                        text = text.chars().take(120_000).collect();
                    }
                    let about = again.borrow().describe(&tab);
                    reply.give(json!({ "text": text, "truncated": cut, "url": about["url"], "title": about["title"] }));
                }),
            );
        }
        "eval" => {
            let Some(id) = find() else { return reply.give(missing()) };
            let Some(js) = text("js") else { return reply.give(protocol::error("eval needs js")) };
            // The browser's own world is where its page scripts live.
            let own = text("world").as_deref() == Some("search");
            browser.borrow().evaluate(
                &id,
                &js,
                own,
                Box::new(move |value| match value {
                    Ok(value) => reply.give(json!({ "value": value })),
                    Err(error) => reply.give(protocol::error(error)),
                }),
            );
        }
        "quit" => {
            if !testing {
                return reply.give(protocol::error("quit only works on a --test run"));
            }
            reply.give(json!({ "quitting": true }));
            let again = browser.clone();
            browser.borrow().later(0.3, Box::new(move || again.borrow().quit()));
        }
        _ => reply.give(protocol::error("unknown")),
    }
}

/// Until the tab has settled, then a beat more for the document's own
/// scripts; or, at the limit, how it is, marked as timed out.
fn wait<B: Browser>(browser: Rc<RefCell<B>>, id: String, limit: std::time::Instant, reply: Reply) {
    let b = browser.borrow();
    if b.settled(&id) {
        let again = browser.clone();
        b.later(
            0.25,
            Box::new(move || {
                let b = again.borrow();
                let mut out = b.describe(&id);
                if let Some(failure) = b.failure(&id) {
                    out.insert("failure".into(), failure.into());
                }
                reply.give(Value::Object(out));
            }),
        );
    } else if std::time::Instant::now() >= limit {
        let mut out = b.describe(&id);
        out.insert("timeout".into(), true.into());
        reply.give(Value::Object(out));
    } else {
        let again = browser.clone();
        b.later(0.1, Box::new(move || wait(again, id, limit, reply)));
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::mpsc;

    #[derive(Default)]
    struct Tab {
        id: String,
        url: String,
        bench: bool,
        loading: bool,
    }

    type Soon = Rc<RefCell<Vec<Box<dyn FnOnce()>>>>;

    #[derive(Default)]
    struct Fake {
        tabs: Vec<Tab>,
        testing: bool,
        soon: Soon,
        quit: Rc<RefCell<bool>>,
    }

    impl Browser for Fake {
        fn testing(&self) -> bool {
            self.testing
        }
        fn tab_ids(&self) -> Vec<String> {
            self.tabs.iter().map(|t| t.id.clone()).collect()
        }
        fn describe(&self, id: &str) -> Map<String, Value> {
            let t = self.tabs.iter().find(|t| t.id == id).unwrap();
            json!({ "id": t.id[..8].to_lowercase(), "url": t.url, "title": "T", "loading": t.loading, "bench": t.bench })
                .as_object()
                .cloned()
                .unwrap()
        }
        fn bench_tab(&self, id: &str) -> bool {
            self.tabs.iter().any(|t| t.id == id && t.bench)
        }
        fn private_tab(&self, _: &str) -> bool {
            false
        }
        fn settled(&self, id: &str) -> bool {
            self.tabs.iter().any(|t| t.id == id && !t.loading)
        }
        fn failure(&self, _: &str) -> Option<String> {
            None
        }
        fn open(&mut self, url: &str, _: bool, _: bool) -> String {
            let id = format!("{:08X}-0000-4000-8000-000000000000", self.tabs.len() + 0x9F);
            self.tabs.push(Tab { id: id.clone(), url: url.into(), bench: true, loading: true });
            id
        }
        fn go(&mut self, id: &str, url: &str) {
            self.tabs.iter_mut().find(|t| t.id == id).unwrap().url = url.into();
        }
        fn close(&mut self, id: &str) {
            self.tabs.retain(|t| t.id != id);
        }
        fn evaluate(&self, _: &str, js: &str, _: bool, done: Box<dyn FnOnce(Result<Value, String>)>) {
            done(if js.contains("innerText") { Ok("x".repeat(120_001).into()) } else { Ok(json!({ "js": js })) })
        }
        fn later(&self, _: f64, then: Box<dyn FnOnce()>) {
            self.soon.borrow_mut().push(then);
        }
        fn quit(&self) {
            *self.quit.borrow_mut() = true;
        }
    }

    fn browser() -> Rc<RefCell<Fake>> {
        let mut fake = Fake { testing: true, ..Fake::default() };
        fake.tabs.push(Tab { id: "1234ABCD-0000-4000-8000-000000000000".into(), url: "https://yours/".into(), ..Tab::default() });
        Rc::new(RefCell::new(fake))
    }

    fn ask(b: &Rc<RefCell<Fake>>, request: Value) -> mpsc::Receiver<Value> {
        let (to, from) = mpsc::channel();
        dispatch(b, Job { request: request.as_object().cloned().unwrap(), reply: Reply::new(to) });
        from
    }

    fn now(b: &Rc<RefCell<Fake>>, request: Value) -> Value {
        ask(b, request).try_recv().expect("answered at once")
    }

    fn pump(b: &Rc<RefCell<Fake>>) {
        let soon = b.borrow().soon.clone();
        loop {
            let next: Vec<_> = soon.borrow_mut().drain(..).collect();
            if next.is_empty() {
                break;
            }
            next.into_iter().for_each(|f| f());
        }
    }

    #[test]
    fn tabs_open_go_and_close() {
        let b = browser();
        let opened = now(&b, json!({"do": "open", "url": "example.com"}));
        assert_eq!(opened["url"], "https://example.com");
        assert_eq!(opened["id"], "000000a0");
        assert_eq!(now(&b, json!({"do": "tabs"}))["tabs"].as_array().unwrap().len(), 2);
        assert_eq!(now(&b, json!({"do": "go", "id": "000000A0", "url": "a.org"}))["url"], "https://a.org");
        assert_eq!(now(&b, json!({"do": "open", "url": "hello world"})), json!({"error": "open needs a url"}));
        assert_eq!(now(&b, json!({"do": "go", "id": "00", "url": "nope"})), json!({"error": "go needs a url"}));
        assert_eq!(now(&b, json!({"do": "go", "id": "ff", "url": "a.org"})), json!({"error": "no tab “ff” — see tabs"}));
        assert_eq!(
            now(&b, json!({"do": "close", "id": "1234"})),
            json!({"error": "not a bench tab — only tabs the bench opened can be closed from here"})
        );
        now(&b, json!({"do": "open", "url": "b.org"}));
        assert_eq!(now(&b, json!({"do": "close", "id": "all"})), json!({"closed": 2}));
        assert_eq!(now(&b, json!({"do": "tabs"}))["tabs"].as_array().unwrap().len(), 1);
        assert_eq!(now(&b, json!({"do": "fly"})), json!({"error": "unknown"}));
    }

    #[test]
    fn outside_a_test_run_only_bench_tabs_answer() {
        let b = browser();
        b.borrow_mut().testing = false;
        assert_eq!(now(&b, json!({"do": "eval", "id": "1234", "js": "1"})), json!({"error": "no tab “1234” — see tabs"}));
        assert_eq!(now(&b, json!({"do": "quit"})), json!({"error": "quit only works on a --test run"}));
    }

    #[test]
    fn wait_answers_once_the_tab_settles() {
        let b = browser();
        now(&b, json!({"do": "open", "url": "a.org"}));
        let answer = ask(&b, json!({"do": "wait", "id": "000000a0"}));
        assert!(answer.try_recv().is_err());
        b.borrow_mut().tabs[1].loading = false;
        pump(&b);
        let done = answer.try_recv().unwrap();
        assert_eq!((done["loading"].clone(), done.get("timeout")), (json!(false), None));

        b.borrow_mut().tabs[1].loading = true;
        let late = ask(&b, json!({"do": "wait", "id": "000000a0", "seconds": 0}));
        pump(&b);
        assert_eq!(late.try_recv().unwrap()["timeout"], true);
    }

    #[test]
    fn text_and_eval_read_the_page() {
        let b = browser();
        let text = now(&b, json!({"do": "text", "id": "1234"}));
        assert_eq!((text["text"].as_str().unwrap().len(), text["truncated"].clone()), (120_000, json!(true)));
        assert_eq!(text["url"], "https://yours/");
        assert_eq!(now(&b, json!({"do": "eval", "id": "1234", "js": "2"})), json!({"value": {"js": "2"}}));
        assert_eq!(now(&b, json!({"do": "eval", "id": "1234"})), json!({"error": "eval needs js"}));
    }

    #[test]
    fn quit_answers_first() {
        let b = browser();
        assert_eq!(now(&b, json!({"do": "quit"})), json!({"quitting": true}));
        assert!(!*b.borrow().quit.borrow());
        pump(&b);
        assert!(*b.borrow().quit.borrow());
    }
}
