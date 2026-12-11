//! Who is on the other end of the socket: only this user. The socket's
//! mode already says so; this says it again, for the day the folder's
//! permissions are not what they were (Bench.accept's getpeereid).

use std::os::fd::AsRawFd;
use std::os::unix::net::UnixStream;

unsafe extern "C" {
    fn getuid() -> u32;
}

#[cfg(target_os = "linux")]
pub fn same_user(stream: &UnixStream) -> bool {
    #[repr(C)]
    struct Ucred {
        pid: i32,
        uid: u32,
        gid: u32,
    }
    unsafe extern "C" {
        fn getsockopt(fd: i32, level: i32, name: i32, value: *mut core::ffi::c_void, len: *mut u32) -> i32;
    }
    const SOL_SOCKET: i32 = 1;
    const SO_PEERCRED: i32 = 17;
    let mut cred = Ucred { pid: 0, uid: u32::MAX, gid: 0 };
    let mut len = std::mem::size_of::<Ucred>() as u32;
    // SAFETY: the buffer is a ucred and its length is given.
    let got = unsafe { getsockopt(stream.as_raw_fd(), SOL_SOCKET, SO_PEERCRED, (&raw mut cred).cast(), &mut len) };
    // SAFETY: getuid can't fail.
    got == 0 && cred.uid == unsafe { getuid() }
}

#[cfg(not(target_os = "linux"))]
pub fn same_user(stream: &UnixStream) -> bool {
    unsafe extern "C" {
        fn getpeereid(fd: i32, uid: *mut u32, gid: *mut u32) -> i32;
    }
    let (mut uid, mut gid) = (u32::MAX, 0u32);
    // SAFETY: both are plain out-parameters.
    let got = unsafe { getpeereid(stream.as_raw_fd(), &mut uid, &mut gid) };
    // SAFETY: getuid can't fail.
    got == 0 && uid == unsafe { getuid() }
}
