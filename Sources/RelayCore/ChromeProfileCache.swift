import Foundation

/// Keep only parsed profiles between links, never the rest of Chrome's Local State.
public struct ChromeProfileCache {
    private struct Revision: Equatable {
        let device: dev_t
        let inode: ino_t
        let size: off_t
        let seconds: Int
        let nanoseconds: Int

        init(_ info: stat) {
            device = info.st_dev
            inode = info.st_ino
            size = info.st_size
            seconds = info.st_mtimespec.tv_sec
            nanoseconds = info.st_mtimespec.tv_nsec
        }
    }

    public private(set) var accessDenied = false
    private let localState: URL
    private var revision: Revision?
    private var profiles: [ChromeProfile] = []

    public init(localState: URL) {
        self.localState = localState
    }

    public static func isPermissionError(_ error: NSError) -> Bool {
        if error.domain == NSPOSIXErrorDomain { return error.code == EPERM || error.code == EACCES }
        guard error.domain == NSCocoaErrorDomain else { return false }
        // FileHandle can wrap EPERM as a write-permission error even on open for reading.
        if [NSFileReadNoPermissionError, NSFileWriteNoPermissionError].contains(error.code) { return true }
        guard let cause = error.userInfo[NSUnderlyingErrorKey] as? NSError else { return false }
        return cause.domain == NSPOSIXErrorDomain && (cause.code == EPERM || cause.code == EACCES)
    }

    public mutating func load() -> [ChromeProfile] {
        accessDenied = false
        do {
            // Check access on every refresh. Read from the same descriptor we
            // inspected so an atomic replacement can't mix two file revisions.
            let file = try FileHandle(forReadingFrom: localState)
            defer { try? file.close() }
            var info = stat()
            let current = fstat(file.fileDescriptor, &info) == 0 ? Revision(info) : nil
            if let current, current == revision { return profiles }
            profiles = ChromeProfileParser.parse(localStateJSON: try file.readToEnd() ?? Data())
            revision = current
        } catch {
            accessDenied = Self.isPermissionError(error as NSError)
            revision = nil
            profiles = []
        }
        return profiles
    }
}
