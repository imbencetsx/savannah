//! The bench's door (Bench.swift's listener and Connection): a Unix socket
//! only this user can open, or on Windows a named pipe only this user can
//! open and no other machine can reach. Each connection gets a thread that
//! reads one line, hands the request to the browser's own thread through
//! `post`, waits as long as the request's patience allows and writes the
//! one answer back.

use std::io::{self, Read, Write};
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc;
use std::thread::JoinHandle;

use serde_json::Value;

use crate::protocol::{self, Job, MAX_REQUEST, Reply};

type Post = Arc<dyn Fn(Job) + Send + Sync>;

/// The bench while it is open; dropping it closes it.
pub struct Server {
    address: PathBuf,
    stop: Arc<AtomicBool>,
    listening: Option<JoinHandle<()>>,
}

impl std::fmt::Debug for Server {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("Server").field("address", &self.address).finish()
    }
}

/// What a connection needs to answer: the token, whether this is a test
/// run, and the way to the browser.
#[derive(Clone)]
struct Door {
    token: Option<Arc<str>>,
    testing: bool,
    post: Post,
}

impl Server {
    /// Opens the bench at `address`. Outside a test run, a request needs
    /// `token`; `post` takes each request to the browser's thread, which
    /// answers through the job's `Reply`.
    pub fn start(address: &Path, token: Option<String>, testing: bool, post: impl Fn(Job) + Send + Sync + 'static) -> io::Result<Server> {
        let door = Door { token: token.map(Arc::from), testing, post: Arc::new(post) };
        let stop = Arc::new(AtomicBool::new(false));
        let listening = imp::listen(address, door, stop.clone())?;
        Ok(Server { address: address.to_path_buf(), stop, listening: Some(listening) })
    }

    pub fn address(&self) -> &Path {
        &self.address
    }
}

impl Drop for Server {
    fn drop(&mut self) {
        self.stop.store(true, Ordering::SeqCst);
        // The listener waits in accept; a knock of its own wakes it to see
        // the door is closing.
        imp::knock(&self.address);
        if let Some(listening) = self.listening.take() {
            let _ = listening.join();
        }
        imp::remove(&self.address);
    }
}

/// One connection, start to end.
fn serve(mut stream: impl Read + Write, door: &Door) {
    let answer = match read_line(&mut stream) {
        Ok(Some(line)) => answer(&line, door),
        Ok(None) => return,
        Err(too_long) => too_long,
    };
    let _ = stream.write_all(&protocol::encode(&answer));
    let _ = stream.flush();
}

/// The first line, without its newline; `None` when the other end left
/// before finishing it.
fn read_line(stream: &mut impl Read) -> Result<Option<Vec<u8>>, Value> {
    let mut bytes = Vec::new();
    let mut chunk = [0u8; 65536];
    loop {
        let count = match stream.read(&mut chunk) {
            Ok(0) | Err(_) => return Ok(None),
            Ok(n) => n,
        };
        let seen = bytes.len();
        bytes.extend_from_slice(&chunk[..count]);
        if let Some(i) = bytes[seen..].iter().position(|&b| b == b'\n') {
            bytes.truncate(seen + i);
            return Ok(Some(bytes));
        }
        if bytes.len() > MAX_REQUEST {
            return Err(protocol::error("request too long"));
        }
    }
}

fn answer(line: &[u8], door: &Door) -> Value {
    let request = match protocol::parse(line) {
        Ok(request) => request,
        Err(answer) => return answer,
    };
    if !protocol::authorized(&request, door.token.as_deref(), door.testing) {
        return protocol::error(protocol::TOKEN_REQUIRED);
    }
    let patience = protocol::patience(&request);
    let (to, from) = mpsc::channel();
    (door.post)(Job { request, reply: Reply::new(to) });
    from.recv_timeout(patience).unwrap_or_else(|_| protocol::no_answer(patience))
}

/// Sends one request and reads its answer: the probes' `cmd`, for this
/// crate's tests and the port's own tools.
pub fn ask(address: &Path, request: &Value) -> io::Result<Value> {
    let mut stream = imp::connect(address)?;
    let mut line = serde_json::to_vec(request)?;
    line.push(b'\n');
    stream.write_all(&line)?;
    let mut out = Vec::new();
    stream.read_to_end(&mut out)?;
    Ok(serde_json::from_slice(&out)?)
}

#[cfg(unix)]
mod imp {
    use super::*;
    use std::os::unix::fs::{DirBuilderExt, PermissionsExt};
    use std::os::unix::net::{UnixListener, UnixStream};
    use std::time::Duration;

    pub fn listen(address: &Path, door: Door, stop: Arc<AtomicBool>) -> io::Result<JoinHandle<()>> {
        if let Some(dir) = address.parent() {
            std::fs::DirBuilder::new().recursive(true).mode(0o700).create(dir)?;
        }
        // A socket left by a run that ended without closing it.
        let _ = std::fs::remove_file(address);
        let listener = UnixListener::bind(address)?;
        std::fs::set_permissions(address, std::fs::Permissions::from_mode(0o600))?;
        std::thread::Builder::new().name("bench".into()).spawn(move || {
            for stream in listener.incoming() {
                if stop.load(Ordering::SeqCst) {
                    break;
                }
                let Ok(stream) = stream else { continue };
                if !crate::peer::same_user(&stream) {
                    continue;
                }
                // A connection that never says anything doesn't keep a
                // thread forever.
                let _ = stream.set_read_timeout(Some(Duration::from_secs(60)));
                let door = door.clone();
                let _ = std::thread::Builder::new().name("bench request".into()).spawn(move || serve(stream, &door));
            }
        })
    }

    pub fn connect(address: &Path) -> io::Result<UnixStream> {
        UnixStream::connect(address)
    }

    pub fn knock(address: &Path) {
        let _ = UnixStream::connect(address);
    }

    pub fn remove(address: &Path) {
        let _ = std::fs::remove_file(address);
    }
}

#[cfg(windows)]
#[allow(unsafe_code)]
mod imp {
    use super::*;
    use std::fs::File;
    use std::os::windows::ffi::OsStrExt;
    use std::os::windows::io::{FromRawHandle, OwnedHandle};
    use windows::Win32::Foundation::{CloseHandle, ERROR_PIPE_CONNECTED, HANDLE, HLOCAL, LocalFree};
    use windows::Win32::Security::Authorization::{
        ConvertSidToStringSidW, ConvertStringSecurityDescriptorToSecurityDescriptorW, SDDL_REVISION_1,
    };
    use windows::Win32::Security::{GetTokenInformation, PSECURITY_DESCRIPTOR, SECURITY_ATTRIBUTES, TOKEN_QUERY, TOKEN_USER, TokenUser};
    use windows::Win32::Storage::FileSystem::{FILE_FLAG_FIRST_PIPE_INSTANCE, FILE_FLAGS_AND_ATTRIBUTES, PIPE_ACCESS_DUPLEX};
    use windows::Win32::System::Pipes::{
        ConnectNamedPipe, CreateNamedPipeW, PIPE_READMODE_BYTE, PIPE_REJECT_REMOTE_CLIENTS, PIPE_TYPE_BYTE,
        PIPE_UNLIMITED_INSTANCES, PIPE_WAIT,
    };
    use windows::Win32::System::Threading::{GetCurrentProcess, OpenProcessToken};
    use windows::core::{PCWSTR, PWSTR};

    /// The pipe's security: this user, and nobody else, may open it.
    struct OwnerOnly(PSECURITY_DESCRIPTOR);
    // SAFETY: the descriptor is plain memory, read-only once made.
    unsafe impl Send for OwnerOnly {}

    impl Drop for OwnerOnly {
        fn drop(&mut self) {
            // SAFETY: made by ConvertStringSecurityDescriptorToSecurityDescriptorW.
            unsafe {
                let _ = LocalFree(Some(HLOCAL(self.0.0)));
            }
        }
    }

    fn wide(text: &str) -> Vec<u16> {
        std::ffi::OsStr::new(text).encode_wide().chain(Some(0)).collect()
    }

    fn other(e: windows::core::Error) -> io::Error {
        io::Error::other(e.to_string())
    }

    /// The SID this process runs as, as text, for the pipe's one ACE.
    fn user_sid() -> io::Result<String> {
        // SAFETY: each call is given buffers of the size it asked for, and
        // the token handle and the SID's text are let go of on the way out.
        unsafe {
            let mut token = HANDLE::default();
            OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &mut token).map_err(other)?;
            let mut size = 0u32;
            let _ = GetTokenInformation(token, TokenUser, None, 0, &mut size);
            let mut buffer = vec![0u64; (size as usize).div_ceil(8)];
            let got = GetTokenInformation(token, TokenUser, Some(buffer.as_mut_ptr().cast()), size, &mut size);
            let _ = CloseHandle(token);
            got.map_err(other)?;
            let user = &*(buffer.as_ptr() as *const TOKEN_USER);
            let mut text = PWSTR::null();
            ConvertSidToStringSidW(user.User.Sid, &mut text).map_err(other)?;
            let sid = text.to_string().map_err(|e| io::Error::other(e.to_string()));
            let _ = LocalFree(Some(HLOCAL(text.0.cast())));
            sid
        }
    }

    fn owner_only() -> io::Result<OwnerOnly> {
        // Protected (P): nothing inherited; one ACE: all access for this user.
        let sddl = wide(&format!("D:P(A;;GA;;;{})", user_sid()?));
        let mut descriptor = PSECURITY_DESCRIPTOR::default();
        // SAFETY: the string is NUL-terminated and outlives the call.
        unsafe {
            ConvertStringSecurityDescriptorToSecurityDescriptorW(PCWSTR(sddl.as_ptr()), SDDL_REVISION_1, &mut descriptor, None)
                .map_err(other)?;
        }
        Ok(OwnerOnly(descriptor))
    }

    fn instance(name: &[u16], security: &OwnerOnly, first: bool) -> io::Result<HANDLE> {
        let attributes = SECURITY_ATTRIBUTES {
            nLength: std::mem::size_of::<SECURITY_ATTRIBUTES>() as u32,
            lpSecurityDescriptor: security.0.0,
            bInheritHandle: false.into(),
        };
        // The first instance must be ours, so a pipe somebody else made
        // first under this name is refused, not joined.
        let flags = if first { FILE_FLAG_FIRST_PIPE_INSTANCE } else { FILE_FLAGS_AND_ATTRIBUTES(0) };
        // SAFETY: the name is NUL-terminated; the attributes outlive the call.
        let pipe = unsafe {
            CreateNamedPipeW(
                PCWSTR(name.as_ptr()),
                PIPE_ACCESS_DUPLEX | flags,
                PIPE_TYPE_BYTE | PIPE_READMODE_BYTE | PIPE_WAIT | PIPE_REJECT_REMOTE_CLIENTS,
                PIPE_UNLIMITED_INSTANCES,
                65536,
                65536,
                0,
                Some(&attributes),
            )
        };
        if pipe.is_invalid() { Err(io::Error::last_os_error()) } else { Ok(pipe) }
    }

    pub fn listen(address: &Path, door: Door, stop: Arc<AtomicBool>) -> io::Result<JoinHandle<()>> {
        let name = wide(&address.to_string_lossy());
        let security = owner_only()?;
        let raw = instance(&name, &security, true)?.0 as isize;
        std::thread::Builder::new()
            .name("bench".into())
            .spawn(move || {
                let mut pipe = HANDLE(raw as *mut _);
                loop {
                    // SAFETY: the pipe is ours and synchronous.
                    let connected = unsafe { ConnectNamedPipe(pipe, None) };
                    let connected =
                        connected.is_ok() || io::Error::last_os_error().raw_os_error() == Some(ERROR_PIPE_CONNECTED.0 as i32);
                    // SAFETY: the handle is ours, and from here the file owns it.
                    let stream = File::from(unsafe { OwnedHandle::from_raw_handle(pipe.0) });
                    if stop.load(Ordering::SeqCst) {
                        break;
                    }
                    // The next instance waits before this one is served, so a
                    // probe never finds the pipe missing while one is answered.
                    let made = instance(&name, &security, false);
                    if connected {
                        let door = door.clone();
                        let _ = std::thread::Builder::new().name("bench request".into()).spawn(move || {
                            serve(&stream, &door);
                            // Until the other end has read the answer: closing
                            // first would throw it away.
                            let _ = stream.sync_all();
                        });
                    }
                    match made {
                        Ok(made) => pipe = made,
                        Err(_) => break,
                    }
                }
            })
            .inspect_err(|_| {
                // SAFETY: the thread never started, so the handle is still ours.
                let _ = unsafe { CloseHandle(HANDLE(raw as *mut _)) };
            })
    }

    /// A pipe that is busy or between instances is tried again for a while,
    /// as Windows' own clients do.
    pub fn connect(address: &Path) -> io::Result<File> {
        let mut tries = 0;
        loop {
            match std::fs::OpenOptions::new().read(true).write(true).open(address) {
                Ok(file) => return Ok(file),
                Err(e) if tries < 100 && matches!(e.raw_os_error(), Some(2 | 231)) => {
                    tries += 1;
                    std::thread::sleep(std::time::Duration::from_millis(20));
                }
                Err(e) => return Err(e),
            }
        }
    }

    pub fn knock(address: &Path) {
        let _ = connect(address);
    }

    pub fn remove(_: &Path) {}
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn address(name: &str) -> PathBuf {
        if cfg!(windows) {
            PathBuf::from(format!(r"\\.\pipe\savannah-bench-test-{name}-{}", std::process::id()))
        } else {
            std::env::temp_dir().join(format!("savannah-bench-{name}-{}", std::process::id())).join("bench.sock")
        }
    }

    /// A browser with nothing in it, answering on a thread of its own.
    fn echo(job: Job) {
        std::thread::spawn(move || match protocol::verb(&job.request) {
            "slow" => drop(job),
            _ => job.reply.give(json!({ "did": protocol::verb(&job.request), "url": "https://a/b" })),
        });
    }

    #[test]
    fn a_request_is_answered_on_the_line() {
        let at = address("answer");
        let server = Server::start(&at, None, true, echo).unwrap();
        assert_eq!(ask(&at, &json!({"do": "tabs"})).unwrap(), json!({"did": "tabs", "url": "https://a/b"}));
        assert_eq!(ask(&at, &json!([1])).unwrap(), json!({"error": "not a JSON object"}));
        drop(server);
        assert!(ask(&at, &json!({"do": "tabs"})).is_err(), "the door closes with the server");
    }

    #[test]
    fn outside_a_test_run_the_token_is_asked_for() {
        let at = address("token");
        let _server = Server::start(&at, Some("secret".into()), false, echo).unwrap();
        assert_eq!(ask(&at, &json!({"do": "tabs"})).unwrap(), json!({"error": protocol::TOKEN_REQUIRED}));
        assert_eq!(ask(&at, &json!({"do": "tabs", "token": "secret"})).unwrap()["did"], "tabs");
    }

    #[test]
    fn a_dropped_request_is_still_answered() {
        let at = address("dropped");
        let _server = Server::start(&at, None, true, echo).unwrap();
        assert_eq!(ask(&at, &json!({"do": "slow"})).unwrap(), json!({"error": "no answer within 25 s"}));
    }

    #[cfg(unix)]
    #[test]
    fn only_this_user_may_open_the_socket() {
        use std::os::unix::fs::PermissionsExt;
        let at = address("mode");
        let _server = Server::start(&at, None, true, echo).unwrap();
        assert_eq!(std::fs::metadata(&at).unwrap().permissions().mode() & 0o777, 0o600);
    }
}
