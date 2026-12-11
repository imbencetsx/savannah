//! What you type has to be a place (Address.swift's `url(from:)`): either it
//! is an address and comes back as one, or nothing comes back, because the
//! alternative is a browser that silently does something else with your
//! keystrokes.

use std::net::Ipv6Addr;

/// Schemes the window can show itself; anything else typed with a scheme
/// is somebody else's job.
const OURS: [&str; 6] = ["http", "https", "file", "about", "data", "search"];

/// The address `typed` means, or `None` when it isn't one.
pub fn url_from(typed: &str) -> Option<String> {
    let text = typed.trim();
    if text.is_empty() || text.contains(' ') {
        return None;
    }
    // Written with a scheme, it is taken at its word.
    if let Some(split) = text.find("://") {
        return OURS.contains(&text[..split].to_lowercase().as_str()).then(|| text.to_string());
    }
    let lower = text.to_lowercase();
    if lower.starts_with("about:") || lower.starts_with("data:") {
        return Some(text.to_string());
    }

    // Everything else has to look like a host before it gets a scheme put
    // in front of it. "hello world" is not a website, and neither is "todo".
    let head = &text[..text.find(['/', '?', '#']).unwrap_or(text.len())];
    if head.contains('@') {
        return None; // an email address
    }
    // An unbracketed IPv6 literal is the whole host. A port needs brackets.
    if head.contains(':') && head.parse::<Ipv6Addr>().is_ok() {
        return Some(format!("http://[{head}]{}", &text[head.len()..]));
    }
    let host_end = head.find(']').map(|i| i + 1).or_else(|| head.find(':')).unwrap_or(head.len());
    let (host, port) = (head[..host_end].to_lowercase(), &head[host_end..]);
    let good_port = port.is_empty()
        || (port.starts_with(':') && port[1..].bytes().all(|b| b.is_ascii_digit()) && port[1..].parse::<u16>().is_ok());

    let octets: Vec<&str> = host.split('.').collect();
    let ipv4 = octets.len() == 4 && octets.iter().all(|o| !o.is_empty() && o.bytes().all(|b| b.is_ascii_digit()) && o.parse::<u8>().is_ok());
    let ipv6 = host.len() > 2 && host.starts_with('[') && host.ends_with(']') && host[1..host.len() - 1].parse::<Ipv6Addr>().is_ok();
    // A port makes a short hostname unambiguous. A letter is needed so
    // "12:30" still isn't one.
    let short_host_with_port = !port.is_empty() && good_port && host.chars().any(char::is_alphabetic) && host_label(&host);
    let direct_http = ipv4 || ipv6 || short_host_with_port || host == "localhost";

    if !(direct_http || looks_like_domain(&host)) {
        return None;
    }
    // A domain with an odd port is still the domain: the URL parser has the
    // last word on it, not this.
    if !good_port {
        return (!direct_http).then(|| format!("https://{text}"));
    }
    // Local servers and IP literals commonly serve HTTP; https can always
    // be asked for by typing it.
    let local = host.ends_with(".localhost") || lan_name(&host);
    Some(format!("{}{text}", if direct_http || local { "http://" } else { "https://" }))
}

/// A name that only means something on a home or office network. No
/// certificate authority names these, so https there is a failure.
pub fn lan_name(host: &str) -> bool {
    ["local", "lan", "home", "home.arpa", "localdomain", "internal"]
        .iter()
        .any(|n| host == *n || host.ends_with(&format!(".{n}")))
}

fn host_label(label: &str) -> bool {
    !label.is_empty() && !label.starts_with('-') && !label.ends_with('-') && label.chars().all(|c| c.is_alphanumeric() || c == '-')
}

fn looks_like_domain(host: &str) -> bool {
    let labels: Vec<&str> = host.split('.').collect();
    // The last label carries the weight: a dotted thing ending in letters is
    // a domain, one ending in digits is a version number.
    labels.len() >= 2
        && labels.iter().all(|l| host_label(l))
        && labels.last().is_some_and(|tld| tld.chars().count() >= 2 && tld.chars().all(char::is_alphabetic))
}

#[cfg(test)]
mod tests {
    use super::url_from;

    #[test]
    fn typed_words_are_places_or_nothing() {
        let cases = [
            ("example.com", Some("https://example.com")),
            ("  example.com/a?b  ", Some("https://example.com/a?b")),
            ("http://127.0.0.1:8080/x", Some("http://127.0.0.1:8080/x")),
            ("127.0.0.1:8080", Some("http://127.0.0.1:8080")),
            ("localhost:3000", Some("http://localhost:3000")),
            ("printer.local", Some("http://printer.local")),
            ("devbox:8080", Some("http://devbox:8080")),
            ("::1", Some("http://[::1]")),
            ("data:text/html,hi", Some("data:text/html,hi")),
            ("mailto://x", None),
            ("hello world", None),
            ("todo", None),
            ("1.2.3", None),
            ("12:30", None),
            ("me@example.com", None),
        ];
        for (typed, want) in cases {
            assert_eq!(url_from(typed).as_deref(), want, "{typed}");
        }
    }
}
