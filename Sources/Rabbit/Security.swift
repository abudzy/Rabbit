import AppKit
import Carbon.HIToolbox

/// Security-related helpers. Rabbit's rules:
///  - no network code, no telemetry, nothing typed or displayed is ever written to disk by Rabbit
///  - the shell comes from the user's account record and must be listed in /etc/shells
///  - the shell's environment is built from an allowlist, not copied from Rabbit's own
///  - Secure Keyboard Entry is on whenever the drop-down has focus
///  - programs in the terminal can neither read nor write the clipboard
@MainActor
enum Security {

    // MARK: Shell

    /// The user's login shell from the account database (not $SHELL, which the
    /// launching environment controls). Falls back to /bin/zsh.
    static func loginShell() -> String {
        if let pw = getpwuid(getuid()), let raw = pw.pointee.pw_shell {
            let shell = String(cString: raw)
            if isApprovedShell(shell) { return shell }
        }
        return "/bin/zsh"
    }

    /// A shell is approved only if it is an absolute path, executable, and listed in /etc/shells.
    static func isApprovedShell(_ path: String) -> Bool {
        guard path.hasPrefix("/"),
              FileManager.default.isExecutableFile(atPath: path),
              let list = try? String(contentsOfFile: "/etc/shells", encoding: .utf8)
        else { return false }
        return list
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.hasPrefix("#") }
            .contains(path)
    }

    static func homeDirectory() -> String {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return String(cString: dir)
        }
        return NSHomeDirectory()
    }

    // MARK: Environment

    /// Language settings passed on from Rabbit's own environment (only when the value looks
    /// like a locale name). Nothing else is passed on.
    private static let localeKeys: Set<String> = [
        "LANG", "LC_ALL", "LC_COLLATE", "LC_CTYPE", "LC_MESSAGES", "LC_MONETARY", "LC_NUMERIC", "LC_TIME",
    ]

    /// The shell's environment, built from an allowlist rather than copied from Rabbit's own.
    /// Whatever launched Rabbit (launchd, `launchctl setenv`, another terminal) can't pass in
    /// variables that change what the shell or the programs it runs do: ZDOTDIR, BASH_ENV,
    /// DYLD_*, PROMPT_COMMAND, NODE_OPTIONS, PYTHONSTARTUP, GIT_* and so on. The login shell
    /// then sets everything else up from your own dotfiles, as in Terminal.app.
    static func childEnvironment(shell: String) -> [String] {
        let inherited = ProcessInfo.processInfo.environment
        var env: [String: String] = [:]
        env["HOME"] = homeDirectory()
        env["SHELL"] = shell
        if let pw = getpwuid(getuid()), let name = pw.pointee.pw_name {
            env["USER"] = String(cString: name)
            env["LOGNAME"] = String(cString: name)
        }
        // The login shell adds the rest of PATH from /etc/paths (path_helper), then your dotfiles.
        env["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin"
        if let temporary = userTemporaryDirectory() {
            env["TMPDIR"] = temporary   // asked of macOS, not inherited
        }
        env["TERM"] = "xterm-256color"
        env["COLORTERM"] = "truecolor"
        env["TERM_PROGRAM"] = "Rabbit"
        for (key, value) in inherited where localeKeys.contains(key) && isLocaleName(value) {
            env[key] = value
        }
        if env["LANG"] == nil { env["LANG"] = "en_US.UTF-8" }
        // The ssh-agent socket macOS sets up at login, so `ssh` can use your keys. Only that one:
        // `launchctl setenv SSH_AUTH_SOCK` could otherwise point ssh at a fake agent that relays
        // your approvals. (Another agent, such as 1Password's or Secretive's, can still be set in
        // your dotfiles or ~/.ssh/config, which Rabbit doesn't touch.)
        if let agent = inherited["SSH_AUTH_SOCK"], isLaunchdAgentSocket(agent) {
            env["SSH_AUTH_SOCK"] = agent
        }
        return env.map { "\($0.key)=\($0.value)" }.sorted()
    }

    /// `/var/run/com.apple.launchd.<id>/Listeners` (or under /private/var/run, or /private/tmp on
    /// older macOS), and a socket that belongs to you.
    static func isLaunchdAgentSocket(_ path: String) -> Bool {
        let suffix = "/Listeners"
        guard path.hasSuffix(suffix), path.count < 200,
              let prefix = ["/var/run/com.apple.launchd.", "/private/var/run/com.apple.launchd.",
                            "/private/tmp/com.apple.launchd."].first(where: { path.hasPrefix($0) }) else { return false }
        let id = path.dropFirst(prefix.count).dropLast(suffix.count)
        guard !id.isEmpty, id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return false }
        var info = stat()
        guard lstat(path, &info) == 0 else { return false }
        return (info.st_mode & S_IFMT) == S_IFSOCK && info.st_uid == getuid()
    }

    /// A locale name such as `en_US.UTF-8`: letters, digits and `_ . @ -` only (no paths).
    private static func isLocaleName(_ value: String) -> Bool {
        !value.isEmpty && value.count <= 64 && value.allSatisfy {
            $0.isASCII && ($0.isLetter || $0.isNumber || "_.@-".contains($0))
        }
    }

    /// Your per-user temporary folder, from macOS (the same one launchd gives apps).
    private static func userTemporaryDirectory() -> String? {
        let size = confstr(_CS_DARWIN_USER_TEMP_DIR, nil, 0)
        guard size > 1 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard confstr(_CS_DARWIN_USER_TEMP_DIR, &buffer, size) == size else { return nil }
        let path = String(cString: buffer)
        return path.hasPrefix("/") ? path : nil
    }

    // MARK: Secure Keyboard Entry

    private static var secureInputEnabled = false

    /// Secure Keyboard Entry stops other processes from reading keystrokes typed into Rabbit
    /// (e.g. passwords at a sudo prompt). Calls are balanced so the system count never leaks.
    static func setSecureKeyboardEntry(_ enabled: Bool) {
        guard enabled != secureInputEnabled else { return }
        if enabled {
            EnableSecureEventInput()
        } else {
            DisableSecureEventInput()
        }
        secureInputEnabled = enabled
    }
}
