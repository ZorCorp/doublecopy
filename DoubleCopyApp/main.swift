import Cocoa
import Foundation
import CommonCrypto
import UserNotifications

// MARK: - DoubleCopy Menu Bar App
// AI-powered clipboard capture for Obsidian via Claude Code

// MARK: - Configuration

struct AppConfig {
    static let appName = "DoubleCopy"
    // Read version from Info.plist to avoid duplication
    static let version: String = {
        if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
            return version
        }
        return "1.0.0"  // Fallback
    }()
    // Double-copy detection interval - now reads from UserSettings
    static var doubleInterval: TimeInterval {
        return UserSettings.shared.doubleCopySensitivity.interval
    }
    static let pollInterval: TimeInterval = 0.3
    static let minContentLength = 3

    // Paths
    static let doubleCopyDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".doublecopy")
    static let configFile = doubleCopyDir.appendingPathComponent("config.json")
    static let logFile = doubleCopyDir.appendingPathComponent("watcher.log")
    static let captureScript = doubleCopyDir.appendingPathComponent("capture.sh")

    // Prerequisites
    static let claudeConfigDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude")
    static let claudeSkillsDir = claudeConfigDir.appendingPathComponent("skills")
    static let vaultManagerSkill = claudeSkillsDir.appendingPathComponent("obsidian-vault-manager")
}

// MARK: - CLI Agent Types

enum CLIAgent: String, CaseIterable {
    case claude = "Claude Code"
    case gemini = "Gemini CLI"
    case codex = "OpenAI Codex"
    case qwen = "Qwen Code"

    var command: String {
        switch self {
        case .claude: return "claude"
        case .gemini: return "gemini"
        case .codex: return "codex"
        case .qwen: return "qwen"
        }
    }

    var isAvailable: Bool {
        switch self {
        case .claude: return true
        case .gemini, .codex, .qwen: return false // Future support
        }
    }
}

// MARK: - Prerequisite Checks (v2.0 — kf-cli based)

enum KfCliStatus: Equatable {
    case notInstalled    // kf binary not found in PATH
    case outdated(installed: String, minimum: String) // Version below minimum
    case ready           // Installed and version OK

    var passed: Bool {
        if case .ready = self { return true }
        return false
    }

    var displayText: String {
        switch self {
        case .notInstalled: return "kf CLI not installed"
        case .outdated(let installed, let minimum): return "v\(installed) installed, v\(minimum) required"
        case .ready: return "Installed"
        }
    }
}

enum PythonStatus {
    case notInstalled
    case missingAnthropicSdk  // Python found but anthropic SDK not installed
    case ready

    var passed: Bool {
        return self == .ready
    }

    var displayText: String {
        switch self {
        case .notInstalled: return "Python 3 not found"
        case .missingAnthropicSdk: return "anthropic SDK not installed"
        case .ready: return "Ready"
        }
    }
}

struct PrerequisiteStatus {
    // System Dependencies
    var nodeJS: Bool = false
    var python: PythonStatus = .notInstalled

    // Core Tools
    var kfCli: KfCliStatus = .notInstalled
    var obsidianApp: Bool = false

    // Obsidian Integration (Optional — enhanced features)
    var obsidianVaultConfigured: Bool = false

    // Core requirements — must pass for DoubleCopy v2.0 to work
    var systemDependenciesPassed: Bool {
        return nodeJS && python.passed
    }

    var coreToolsPassed: Bool {
        return kfCli.passed && obsidianApp
    }

    // All core requirements passed
    var allPassed: Bool {
        return systemDependenciesPassed && coreToolsPassed
    }

    // Group counts
    var systemDependenciesCount: (passed: Int, total: Int) {
        let passed = [nodeJS, python.passed].filter { $0 }.count
        return (passed, 2)
    }

    var coreToolsCount: (passed: Int, total: Int) {
        let passed = [kfCli.passed, obsidianApp].filter { $0 }.count
        return (passed, 2)
    }

    var optionalCount: (passed: Int, total: Int) {
        let passed = [obsidianVaultConfigured].filter { $0 }.count
        return (passed, 1)
    }

    var passedCount: Int {
        return systemDependenciesCount.passed + coreToolsCount.passed
    }

    var totalCount: Int { return 4 }  // 2 system + 2 core
}

// MARK: - REST API Configuration (Legacy — retained for config migration)

struct RestApiConfig {
    var httpPort: Int = 27123
    var httpsPort: Int = 27124
    var enableInsecure: Bool = true
    var apiKey: String = ""

    var isValid: Bool {
        return !apiKey.isEmpty
    }
}

// MARK: - kf-cli Constants

struct KfCliConfig {
    static let minimumVersion = "2.0.0"
    static let npmPackage = "kf-cli"  // npm install -g kf-cli
}

// MARK: - Double-Copy Sensitivity

enum DoubleCopySensitivity: String, CaseIterable {
    case fast = "Fast"           // 0.5s - Quick double-tap
    case normal = "Normal"       // 0.8s - Balanced (default)
    case relaxed = "Relaxed"     // 1.2s - More forgiving
    case slow = "Slow"           // 1.5s - Legacy behavior

    var interval: TimeInterval {
        switch self {
        case .fast: return 0.5
        case .normal: return 0.8
        case .relaxed: return 1.2
        case .slow: return 1.5
        }
    }

    var description: String {
        switch self {
        case .fast: return "Fast (0.5s) - Quick double-tap"
        case .normal: return "Normal (0.8s) - Balanced"
        case .relaxed: return "Relaxed (1.2s) - Forgiving"
        case .slow: return "Slow (1.5s) - Legacy"
        }
    }
}

// MARK: - Cached Prerequisite Status

struct CachedPrerequisiteStatus: Codable {
    var allPassed: Bool = false
    var lastChecked: Date = Date.distantPast

    // Cache is valid for 24 hours if all passed
    var isValid: Bool {
        guard allPassed else { return false }
        return Date().timeIntervalSince(lastChecked) < 86400  // 24 hours
    }
}

// MARK: - Queue Settings

enum QueueTriggerMode: String, CaseIterable {
    case manual = "Manual"
    case gitPull = "Git Pull"
    case automatic = "Automatic"

    var description: String {
        switch self {
        case .manual: return "Manual - Run process-queue.sh yourself"
        case .gitPull: return "Git Pull - Process after detecting new queue files"
        case .automatic: return "Automatic - Watch queue directory continuously"
        }
    }
}

struct QueueSettings: Codable {
    var enabled: Bool = true
    var triggerMode: QueueTriggerMode = .gitPull
    var queueDirPath: String = ".github/data/queue"  // Relative to vault
    var lastProcessed: Date = Date.distantPast
    var lastQueueCount: Int = 0

    enum CodingKeys: String, CodingKey {
        case enabled, triggerMode, queueDirPath, lastProcessed, lastQueueCount
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        if let modeStr = try container.decodeIfPresent(String.self, forKey: .triggerMode) {
            triggerMode = QueueTriggerMode(rawValue: modeStr) ?? .gitPull
        }
        queueDirPath = try container.decodeIfPresent(String.self, forKey: .queueDirPath) ?? ".github/data/queue"
        if let timestamp = try container.decodeIfPresent(TimeInterval.self, forKey: .lastProcessed) {
            lastProcessed = Date(timeIntervalSince1970: timestamp)
        }
        lastQueueCount = try container.decodeIfPresent(Int.self, forKey: .lastQueueCount) ?? 0
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(enabled, forKey: .enabled)
        try container.encode(triggerMode.rawValue, forKey: .triggerMode)
        try container.encode(queueDirPath, forKey: .queueDirPath)
        try container.encode(lastProcessed.timeIntervalSince1970, forKey: .lastProcessed)
        try container.encode(lastQueueCount, forKey: .lastQueueCount)
    }
}

// MARK: - User Settings

class UserSettings: NSObject {
    static let shared = UserSettings()

    var selectedAgent: CLIAgent = .claude
    var obsidianVaultPath: String = ""
    var sharehubPath: String = ""  // For /publish command
    var captureCommand: String = "capture"  // v2.0: kf CLI command (legacy setting, kept for config compat)
    var restApiConfig: RestApiConfig = RestApiConfig()
    var setupSkipped: Bool = false

    // Double-copy sensitivity (default: normal = 0.8s)
    var doubleCopySensitivity: DoubleCopySensitivity = .normal

    // Cached prerequisite status to avoid slow checks on startup
    var cachedPrerequisites: CachedPrerequisiteStatus = CachedPrerequisiteStatus()

    // Template paths (legacy — kf CLI handles templates internally in v2.0)
    var templatePaths: [String] = []

    // Fallback allowed tools (used only if template has no allowed-tools in frontmatter)
    var fallbackAllowedTools: String = "Skill,Bash,Read,Write,WebFetch,SlashCommand"

    // Queue settings for GitHub Actions queue monitoring
    var queueSettings: QueueSettings = QueueSettings()

    private override init() {
        super.init()
        load()
    }

    func load() {
        if FileManager.default.fileExists(atPath: AppConfig.configFile.path),
           let data = try? Data(contentsOf: AppConfig.configFile),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let agent = json["selectedAgent"] as? String {
                selectedAgent = CLIAgent(rawValue: agent) ?? .claude
            }
            obsidianVaultPath = json["obsidianVaultPath"] as? String ?? ""
            sharehubPath = json["sharehubPath"] as? String ?? ""
            captureCommand = json["captureCommand"] as? String ?? "capture"
            setupSkipped = json["setupSkipped"] as? Bool ?? false

            // Load template paths (if customized)
            if let paths = json["templatePaths"] as? [String], !paths.isEmpty {
                templatePaths = paths
            }
            if let fallbackTools = json["fallbackAllowedTools"] as? String, !fallbackTools.isEmpty {
                fallbackAllowedTools = fallbackTools
            }

            // Load REST API config
            if let restApi = json["restApiConfig"] as? [String: Any] {
                restApiConfig.httpPort = restApi["httpPort"] as? Int ?? 27123
                restApiConfig.httpsPort = restApi["httpsPort"] as? Int ?? 27124
                restApiConfig.enableInsecure = restApi["enableInsecure"] as? Bool ?? true
                restApiConfig.apiKey = restApi["apiKey"] as? String ?? ""
            }

            // Load double-copy sensitivity
            if let sensitivity = json["doubleCopySensitivity"] as? String {
                doubleCopySensitivity = DoubleCopySensitivity(rawValue: sensitivity) ?? .normal
            }

            // Load cached prerequisite status
            if let cached = json["cachedPrerequisites"] as? [String: Any] {
                cachedPrerequisites.allPassed = cached["allPassed"] as? Bool ?? false
                if let timestamp = cached["lastChecked"] as? TimeInterval {
                    cachedPrerequisites.lastChecked = Date(timeIntervalSince1970: timestamp)
                }
            }

            // Load queue settings
            if let queueJson = json["queueSettings"] as? [String: Any] {
                queueSettings.enabled = queueJson["enabled"] as? Bool ?? true
                if let modeStr = queueJson["triggerMode"] as? String {
                    queueSettings.triggerMode = QueueTriggerMode(rawValue: modeStr) ?? .gitPull
                }
                queueSettings.queueDirPath = queueJson["queueDirPath"] as? String ?? ".github/data/queue"
                if let timestamp = queueJson["lastProcessed"] as? TimeInterval {
                    queueSettings.lastProcessed = Date(timeIntervalSince1970: timestamp)
                }
                queueSettings.lastQueueCount = queueJson["lastQueueCount"] as? Int ?? 0
            }

            // v2.0 Migration: update old captureCommand to v2.0 kf CLI format
            var needsMigration = false
            if captureCommand == "/capture" || captureCommand == "/kf-claude:capture" {
                captureCommand = "capture"
                needsMigration = true
            }
            // v2.0 Migration: clear legacy template paths (kf CLI handles templates internally)
            if templatePaths.contains(where: { $0.contains("kf-claude") || $0.contains("obsidian-vault-manager") }) {
                templatePaths = []
                needsMigration = true
            }
            if needsMigration {
                // Save will be called after load completes
                DispatchQueue.main.async { [weak self] in
                    self?.save()
                }
            }
        }
    }

    func save() {
        let json: [String: Any] = [
            "selectedAgent": selectedAgent.rawValue,
            "obsidianVaultPath": obsidianVaultPath,
            "sharehubPath": sharehubPath,
            "captureCommand": captureCommand,
            "setupSkipped": setupSkipped,
            "templatePaths": templatePaths,
            "fallbackAllowedTools": fallbackAllowedTools,
            "doubleCopySensitivity": doubleCopySensitivity.rawValue,
            "restApiConfig": [
                "httpPort": restApiConfig.httpPort,
                "httpsPort": restApiConfig.httpsPort,
                "enableInsecure": restApiConfig.enableInsecure,
                "apiKey": restApiConfig.apiKey
            ],
            "cachedPrerequisites": [
                "allPassed": cachedPrerequisites.allPassed,
                // claudeAuthPassed removed in v2.0
                "lastChecked": cachedPrerequisites.lastChecked.timeIntervalSince1970
            ],
            "queueSettings": [
                "enabled": queueSettings.enabled,
                "triggerMode": queueSettings.triggerMode.rawValue,
                "queueDirPath": queueSettings.queueDirPath,
                "lastProcessed": queueSettings.lastProcessed.timeIntervalSince1970,
                "lastQueueCount": queueSettings.lastQueueCount
            ]
        ]
        if let data = try? JSONSerialization.data(withJSONObject: json, options: .prettyPrinted) {
            try? FileManager.default.createDirectory(at: AppConfig.doubleCopyDir, withIntermediateDirectories: true)
            try? data.write(to: AppConfig.configFile)
        }
    }

    // Load REST API config from Obsidian plugin's data.json
    func loadRestApiConfigFromPlugin() -> Bool {
        let vaultPath = NSString(string: obsidianVaultPath).expandingTildeInPath
        let pluginDataPath = "\(vaultPath)/.obsidian/plugins/obsidian-local-rest-api/data.json"

        guard FileManager.default.fileExists(atPath: pluginDataPath),
              let data = try? Data(contentsOf: URL(fileURLWithPath: pluginDataPath)),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return false
        }

        restApiConfig.httpPort = json["insecurePort"] as? Int ?? 27123
        restApiConfig.httpsPort = json["port"] as? Int ?? 27124
        restApiConfig.enableInsecure = json["enableInsecureServer"] as? Bool ?? true
        restApiConfig.apiKey = json["apiKey"] as? String ?? ""
        save()
        return restApiConfig.isValid
    }
}

// MARK: - Prerequisite Checker (v2.0 — kf-cli based)

class PrerequisiteChecker {
    static let shared = PrerequisiteChecker()

    func checkAll() -> PrerequisiteStatus {
        var status = PrerequisiteStatus()

        // System Dependencies
        status.nodeJS = checkNodeJS()
        status.python = checkPython()

        // Core Tools
        status.kfCli = checkKfCli()
        status.obsidianApp = checkObsidianApp()

        // Optional: Obsidian vault configured
        status.obsidianVaultConfigured = !UserSettings.shared.obsidianVaultPath.isEmpty

        return status
    }

    // MARK: - kf-cli Check

    func checkKfCli() -> KfCliStatus {
        // Check if kf binary is available in PATH
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-l", "-c", "which kf"]

        let outputPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
            if process.terminationStatus != 0 {
                return .notInstalled
            }
        } catch {
            return .notInstalled
        }

        // kf found — check version
        let versionProcess = Process()
        versionProcess.executableURL = URL(fileURLWithPath: "/bin/zsh")
        versionProcess.arguments = ["-l", "-c", "kf --version 2>/dev/null"]

        let versionPipe = Pipe()
        versionProcess.standardOutput = versionPipe
        versionProcess.standardError = FileHandle.nullDevice

        do {
            try versionProcess.run()
            versionProcess.waitUntilExit()

            let versionData = versionPipe.fileHandleForReading.readDataToEndOfFile()
            let versionOutput = String(data: versionData, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            // Extract version number (e.g., "kf-cli v2.0.0" or "2.0.0")
            let version = versionOutput
                .replacingOccurrences(of: "kf-cli", with: "")
                .replacingOccurrences(of: "v", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)

            if !version.isEmpty && compareVersions(version, KfCliConfig.minimumVersion) < 0 {
                return .outdated(installed: version, minimum: KfCliConfig.minimumVersion)
            }
        } catch {
            // Could not check version — assume OK if binary exists
        }

        return .ready
    }

    /// Compare semantic versions. Returns -1, 0, or 1.
    private func compareVersions(_ a: String, _ b: String) -> Int {
        let aParts = a.split(separator: ".").compactMap { Int($0) }
        let bParts = b.split(separator: ".").compactMap { Int($0) }
        let maxLen = max(aParts.count, bParts.count)
        for i in 0..<maxLen {
            let av = i < aParts.count ? aParts[i] : 0
            let bv = i < bParts.count ? bParts[i] : 0
            if av < bv { return -1 }
            if av > bv { return 1 }
        }
        return 0
    }

    // MARK: - Python Check

    func checkPython() -> PythonStatus {
        // Check if Python 3 is available
        let pythonPaths = [
            "/usr/bin/python3",
            "/usr/local/bin/python3",
            "/opt/homebrew/bin/python3"
        ]

        var pythonFound = false
        for path in pythonPaths {
            if FileManager.default.fileExists(atPath: path) {
                pythonFound = true
                break
            }
        }

        if !pythonFound {
            // Try PATH
            let whichProcess = Process()
            whichProcess.executableURL = URL(fileURLWithPath: "/usr/bin/which")
            whichProcess.arguments = ["python3"]
            whichProcess.standardOutput = FileHandle.nullDevice
            whichProcess.standardError = FileHandle.nullDevice
            do {
                try whichProcess.run()
                whichProcess.waitUntilExit()
                pythonFound = whichProcess.terminationStatus == 0
            } catch {}
        }

        if !pythonFound {
            return .notInstalled
        }

        // Check if anthropic SDK is installed
        let sdkProcess = Process()
        sdkProcess.executableURL = URL(fileURLWithPath: "/bin/zsh")
        sdkProcess.arguments = ["-l", "-c", "python3 -c 'import anthropic' 2>/dev/null"]
        sdkProcess.standardOutput = FileHandle.nullDevice
        sdkProcess.standardError = FileHandle.nullDevice

        do {
            try sdkProcess.run()
            sdkProcess.waitUntilExit()
            if sdkProcess.terminationStatus != 0 {
                return .missingAnthropicSdk
            }
        } catch {
            return .missingAnthropicSdk
        }

        return .ready
    }

    // MARK: - Node.js Check

    func checkNodeJS() -> Bool {
        let nodePaths = [
            "/usr/local/bin/node",
            "/opt/homebrew/bin/node",
            "/usr/bin/node"
        ]

        for path in nodePaths {
            if FileManager.default.fileExists(atPath: path) {
                return true
            }
        }

        // Fallback: check PATH
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/which")
        process.arguments = ["node"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    // MARK: - Obsidian App Check

    func checkObsidianApp() -> Bool {
        let obsidianPaths = [
            "/Applications/Obsidian.app",
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Obsidian.app").path
        ]
        return obsidianPaths.contains { FileManager.default.fileExists(atPath: $0) }
    }
}

// MARK: - Prerequisites Window Controller

class PrerequisitesWindowController: NSWindowController {
    // Installation mode
    enum InstallationMode {
        case manual      // User clicks each Fix button
        case automatic   // Full automation with progress
    }

    // Auto-installer state
    enum AutoInstallerState {
        case idle
        case running(step: String)
        case waitingForUser(action: String)
        case completed
        case failed(error: String)
    }

    private var installationMode: InstallationMode = .manual
    private var autoInstallerState: AutoInstallerState = .idle
    private var autoInstallTask: DispatchWorkItem?

    // Sub-task UI elements - indexed by flat task index
    private var taskStatusIcons: [NSTextField] = []
    private var taskLabels: [NSTextField] = []
    private var taskActionButtons: [NSButton] = []

    // Group header labels
    private var groupHeaderLabels: [NSTextField] = []

    // Mode toggle UI
    private var modeBox: NSBox!
    private var modeLabel: NSTextField!
    private var modeToggleButton: NSButton!
    private var autoProgressLabel: NSTextField!

    private var refreshButton: NSButton!
    private var continueButton: NSButton!
    private var skipButton: NSButton!
    private var currentStatus: PrerequisiteStatus?
    private var scrollView: NSScrollView!

    // Sub-task definitions with actions
    struct SubTask {
        let id: String
        let name: String
        let actionLabel: String?  // nil = no button, just info
        let instruction: String?  // shown instead of button if no action
    }

    struct PrerequisiteGroup {
        let name: String
        let tasks: [SubTask]
        let isOptional: Bool
    }

    let groups: [PrerequisiteGroup] = [
        PrerequisiteGroup(
            name: "System Dependencies",
            tasks: [
                SubTask(id: "nodeJS", name: "Node.js", actionLabel: "Install", instruction: nil),
                SubTask(id: "python", name: "Python 3 + anthropic SDK", actionLabel: "Install", instruction: nil)
            ],
            isOptional: false
        ),
        PrerequisiteGroup(
            name: "Core Tools",
            tasks: [
                SubTask(id: "kfCli", name: "kf CLI", actionLabel: "Install", instruction: nil),
                SubTask(id: "obsidianApp", name: "Obsidian App", actionLabel: "Download", instruction: nil)
            ],
            isOptional: false
        ),
        PrerequisiteGroup(
            name: "Configuration (Optional)",
            tasks: [
                SubTask(id: "vaultPath", name: "Obsidian Vault Path", actionLabel: "Set", instruction: nil)
            ],
            isOptional: true
        )
    ]

    convenience init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 780),  // Taller to show full list
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "DoubleCopy Setup"
        window.center()
        self.init(window: window)
        setupUI()
        refreshStatus()
    }

    private func setupUI() {
        guard let contentView = window?.contentView else { return }

        // Title
        let titleLabel = NSTextField(labelWithString: "DoubleCopy Setup")
        titleLabel.font = NSFont.boldSystemFont(ofSize: 20)
        titleLabel.frame = NSRect(x: 20, y: 730, width: 520, height: 30)
        contentView.addSubview(titleLabel)

        let subtitleLabel = NSTextField(labelWithString: "Configure components for AI-powered clipboard capture")
        subtitleLabel.font = NSFont.systemFont(ofSize: 13)
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.frame = NSRect(x: 20, y: 705, width: 520, height: 20)
        contentView.addSubview(subtitleLabel)

        // Mode toggle section (will be hidden if all pass)
        modeBox = NSBox()
        modeBox.boxType = .custom
        modeBox.fillColor = NSColor.controlBackgroundColor
        modeBox.borderWidth = 1
        modeBox.borderColor = NSColor.separatorColor
        modeBox.cornerRadius = 8
        modeBox.frame = NSRect(x: 20, y: 645, width: 520, height: 50)
        contentView.addSubview(modeBox)

        modeLabel = NSTextField(labelWithString: "Installation Mode:")
        modeLabel.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        modeLabel.frame = NSRect(x: 35, y: 660, width: 120, height: 18)
        contentView.addSubview(modeLabel)

        modeToggleButton = NSButton(title: "🚀 Auto Install", target: self, action: #selector(toggleInstallationMode))
        modeToggleButton.bezelStyle = .rounded
        modeToggleButton.frame = NSRect(x: 160, y: 655, width: 120, height: 28)
        contentView.addSubview(modeToggleButton)

        autoProgressLabel = NSTextField(labelWithString: "Click to run full automated setup")
        autoProgressLabel.font = NSFont.systemFont(ofSize: 11)
        autoProgressLabel.textColor = .secondaryLabelColor
        autoProgressLabel.frame = NSRect(x: 290, y: 660, width: 240, height: 18)
        autoProgressLabel.isEditable = false
        autoProgressLabel.isBordered = false
        autoProgressLabel.backgroundColor = .clear
        contentView.addSubview(autoProgressLabel)

        // Scrollable content area
        scrollView = NSScrollView(frame: NSRect(x: 10, y: 55, width: 540, height: 580))
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

        let documentView = NSView(frame: NSRect(x: 0, y: 0, width: 520, height: 500))
        scrollView.documentView = documentView
        contentView.addSubview(scrollView)

        // Calculate total height needed
        var totalTasks = 0
        for group in groups {
            totalTasks += group.tasks.count
        }
        let contentHeight = CGFloat(groups.count * 35 + totalTasks * 28 + 20)
        documentView.frame = NSRect(x: 0, y: 0, width: 520, height: max(contentHeight, 480))

        // Create groups with sub-tasks
        var y = Int(documentView.frame.height) - 10

        for (_, group) in groups.enumerated() {
            // Group header
            let headerBg = NSBox()
            headerBg.boxType = .custom
            headerBg.fillColor = NSColor.controlBackgroundColor.withAlphaComponent(0.5)
            headerBg.borderWidth = 0
            headerBg.cornerRadius = 6
            headerBg.frame = NSRect(x: 10, y: y - 28, width: 500, height: 28)
            documentView.addSubview(headerBg)

            let optionalTag = group.isOptional ? " (Optional)" : ""
            let headerLabel = NSTextField(labelWithString: "\(group.name)\(optionalTag)")
            headerLabel.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
            headerLabel.textColor = group.isOptional ? .secondaryLabelColor : .labelColor
            headerLabel.frame = NSRect(x: 20, y: y - 25, width: 300, height: 20)
            documentView.addSubview(headerLabel)
            groupHeaderLabels.append(headerLabel)

            y -= 35

            // Sub-tasks
            for (_, task) in group.tasks.enumerated() {
                // Status LED
                let statusIcon = NSTextField(labelWithString: "⏳")
                statusIcon.font = NSFont.systemFont(ofSize: 14)
                statusIcon.frame = NSRect(x: 25, y: y - 22, width: 22, height: 20)
                documentView.addSubview(statusIcon)
                taskStatusIcons.append(statusIcon)

                // Task name
                let taskLabel = NSTextField(labelWithString: task.name)
                taskLabel.font = NSFont.systemFont(ofSize: 12)
                taskLabel.frame = NSRect(x: 50, y: y - 22, width: 300, height: 18)
                documentView.addSubview(taskLabel)
                taskLabels.append(taskLabel)

                // Action button or instruction
                if let actionLabel = task.actionLabel {
                    let btn = NSButton(title: actionLabel, target: self, action: #selector(taskActionClicked(_:)))
                    btn.bezelStyle = .rounded
                    btn.controlSize = .small
                    btn.font = NSFont.systemFont(ofSize: 11)
                    btn.tag = taskStatusIcons.count - 1  // Use current index
                    btn.frame = NSRect(x: 420, y: y - 24, width: 80, height: 22)
                    documentView.addSubview(btn)
                    taskActionButtons.append(btn)
                } else if let instruction = task.instruction {
                    let instrLabel = NSTextField(labelWithString: instruction)
                    instrLabel.font = NSFont.systemFont(ofSize: 10)
                    instrLabel.textColor = .tertiaryLabelColor
                    instrLabel.frame = NSRect(x: 380, y: y - 22, width: 120, height: 16)
                    documentView.addSubview(instrLabel)
                    // Add dummy button to keep array alignment
                    let dummyBtn = NSButton(title: "", target: nil, action: nil)
                    dummyBtn.isHidden = true
                    taskActionButtons.append(dummyBtn)
                } else {
                    // Add dummy button to keep array alignment
                    let dummyBtn = NSButton(title: "", target: nil, action: nil)
                    dummyBtn.isHidden = true
                    taskActionButtons.append(dummyBtn)
                }

                y -= 28
            }

            y -= 8  // Space between groups
        }

        // Buttons row at bottom
        skipButton = NSButton(title: "Skip for Now", target: self, action: #selector(skipSetup))
        skipButton.bezelStyle = .rounded
        skipButton.frame = NSRect(x: 20, y: 15, width: 120, height: 32)
        contentView.addSubview(skipButton)

        refreshButton = NSButton(title: "Refresh", target: self, action: #selector(refreshStatus))
        refreshButton.bezelStyle = .rounded
        refreshButton.frame = NSRect(x: 340, y: 15, width: 100, height: 32)
        contentView.addSubview(refreshButton)

        continueButton = NSButton(title: "Continue", target: self, action: #selector(continueSetup))
        continueButton.bezelStyle = .rounded
        continueButton.keyEquivalent = "\r"
        continueButton.frame = NSRect(x: 450, y: 15, width: 100, height: 32)
        contentView.addSubview(continueButton)
    }

    @objc func refreshStatus() {
        let status = PrerequisiteChecker.shared.checkAll()
        currentStatus = status

        // Task index counter
        var taskIdx = 0

        // Group 0: System Dependencies (indices 0, 1)
        // 0: Node.js
        updateTask(taskIdx, passed: status.nodeJS, optional: false)
        taskActionButtons[taskIdx].title = status.nodeJS ? "✓" : "Install"
        taskActionButtons[taskIdx].isEnabled = !status.nodeJS
        taskIdx += 1

        // 1: Python 3 + anthropic SDK
        updateTask(taskIdx, passed: status.python.passed, optional: false, hint: status.python.displayText)
        taskActionButtons[taskIdx].title = status.python.passed ? "✓" : "Install"
        taskActionButtons[taskIdx].isEnabled = !status.python.passed
        taskIdx += 1

        // Group 1: Core Tools (indices 2, 3)
        // 2: kf CLI
        updateTask(taskIdx, passed: status.kfCli.passed, optional: false, hint: status.kfCli.displayText)
        taskActionButtons[taskIdx].title = status.kfCli.passed ? "✓" : "Install"
        taskActionButtons[taskIdx].isEnabled = !status.kfCli.passed
        taskIdx += 1

        // 3: Obsidian App
        updateTask(taskIdx, passed: status.obsidianApp, optional: false)
        taskActionButtons[taskIdx].title = status.obsidianApp ? "✓" : "Download"
        taskActionButtons[taskIdx].isEnabled = !status.obsidianApp
        taskIdx += 1

        // Group 2: Configuration - Optional (index 4)
        // 4: Vault path
        updateTask(taskIdx, passed: status.obsidianVaultConfigured, optional: true)
        taskActionButtons[taskIdx].title = status.obsidianVaultConfigured ? "Change" : "Set"
        taskActionButtons[taskIdx].isEnabled = true

        // Update continue button
        if status.allPassed {
            continueButton.title = "Start DoubleCopy"
            continueButton.isEnabled = true
        } else {
            continueButton.title = "Continue (\(status.passedCount)/\(status.totalCount))"
            continueButton.isEnabled = false
        }

        // Hide/show mode toggle section based on status
        let showModeToggle = !status.allPassed
        modeBox.isHidden = !showModeToggle
        modeLabel.isHidden = !showModeToggle
        modeToggleButton.isHidden = !showModeToggle
        autoProgressLabel.isHidden = !showModeToggle

        // Expand scroll view when mode toggle is hidden
        if showModeToggle {
            scrollView.frame = NSRect(x: 10, y: 55, width: 540, height: 580)
        } else {
            scrollView.frame = NSRect(x: 10, y: 55, width: 540, height: 640)
        }

        // Update cache
        UserSettings.shared.cachedPrerequisites.allPassed = status.allPassed
        UserSettings.shared.cachedPrerequisites.lastChecked = Date()
        UserSettings.shared.save()

        // Update menu bar icon to reflect prerequisite status
        (NSApp.delegate as? AppDelegate)?.updateStatusMenu()
    }

    private func updateTask(_ index: Int, passed: Bool, optional: Bool, hint: String? = nil) {
        guard index < taskStatusIcons.count else { return }

        // Update status LED
        if passed {
            taskStatusIcons[index].stringValue = "✅"
        } else if optional {
            taskStatusIcons[index].stringValue = "ℹ️"
        } else {
            taskStatusIcons[index].stringValue = "❌"
        }

        // Update label color and add hint if provided
        if let hint = hint, !hint.isEmpty {
            let baseName = groups.flatMap { $0.tasks }[index].name
            taskLabels[index].stringValue = "\(baseName) - \(hint)"
            taskLabels[index].textColor = passed ? .secondaryLabelColor : (optional ? .secondaryLabelColor : .labelColor)
        } else {
            taskLabels[index].textColor = passed ? .secondaryLabelColor : .labelColor
        }
    }

    @objc func taskActionClicked(_ sender: NSButton) {
        let taskIndex = sender.tag
        guard currentStatus != nil else { return }

        // Map task index to action (v2.0 layout)
        switch taskIndex {
        case 0: // Node.js
            installNodeJS()
        case 1: // Python 3 + anthropic SDK
            installPython()
        case 2: // kf CLI
            installKfCli()
        case 3: // Obsidian App
            downloadObsidian()
        case 4: // Vault path
            openPreferences()
        default:
            break
        }
    }

    // MARK: - System Dependencies Actions

    private func installNodeJS() {
        if let url = URL(string: "https://nodejs.org/en/download/") {
            NSWorkspace.shared.open(url)
        }
        showAlert(title: "Install Node.js",
                  message: "Download and install Node.js LTS from nodejs.org.\n\nNode.js is required for kf CLI to run.")
    }

    private func installPython() {
        let status = currentStatus?.python ?? .notInstalled

        if case .missingAnthropicSdk = status {
            // Python exists but SDK missing — offer to install
            let alert = NSAlert()
            alert.messageText = "Install anthropic SDK"
            alert.informativeText = "Python 3 is installed but the anthropic SDK is missing.\n\nClick Install to run:\npip3 install anthropic"
            alert.addButton(withTitle: "Install")
            alert.addButton(withTitle: "Cancel")

            if alert.runModal() == .alertFirstButtonReturn {
                DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                    let process = Process()
                    process.executableURL = URL(fileURLWithPath: "/bin/zsh")
                    process.arguments = ["-l", "-c", "pip3 install anthropic"]
                    process.standardOutput = FileHandle.nullDevice
                    process.standardError = FileHandle.nullDevice
                    try? process.run()
                    process.waitUntilExit()

                    DispatchQueue.main.async {
                        if process.terminationStatus == 0 {
                            self?.showAlert(title: "SDK Installed", message: "The anthropic Python SDK was installed successfully.")
                        } else {
                            self?.showAlert(title: "Installation Failed",
                                           message: "Could not install anthropic SDK.\n\nTry running manually:\npip3 install anthropic")
                        }
                        self?.refreshStatus()
                    }
                }
            }
        } else {
            // Python not found — macOS 12.3+ should have it, but guide user
            showAlert(title: "Install Python 3",
                      message: "Python 3 is required for AI features.\n\nmacOS 12.3+ includes Python 3. If missing, install via:\nbrew install python3\n\nThen install the SDK:\npip3 install anthropic")
        }
    }

    // MARK: - Core Tools Actions

    private func installKfCli() {
        let alert = NSAlert()
        alert.messageText = "Install kf CLI"
        alert.informativeText = "kf CLI is the core tool for DoubleCopy v2.0.\n\nClick Install to run:\nnpm install -g kf-cli\n\nRequires Node.js to be installed first."
        alert.addButton(withTitle: "Install")
        alert.addButton(withTitle: "Cancel")

        if alert.runModal() == .alertFirstButtonReturn {
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/bin/zsh")
                process.arguments = ["-l", "-c", "npm install -g kf-cli"]

                let outputPipe = Pipe()
                process.standardOutput = outputPipe
                process.standardError = outputPipe

                try? process.run()
                process.waitUntilExit()

                DispatchQueue.main.async {
                    if process.terminationStatus == 0 {
                        self?.showAlert(title: "kf CLI Installed",
                                       message: "kf CLI was installed successfully.\n\nRun 'kf --version' in Terminal to verify.")
                    } else {
                        let output = String(data: outputPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                        self?.showAlert(title: "Installation Failed",
                                       message: "Could not install kf CLI.\n\nTry running manually:\nnpm install -g kf-cli\n\nError: \(output.prefix(200))")
                    }
                    self?.refreshStatus()
                }
            }
        }
    }

    private func loginClaude() {
        // Legacy — retained for possible future use
        let script = "tell application \"Terminal\" to activate"
        if let appleScript = NSAppleScript(source: script) {
            appleScript.executeAndReturnError(nil)
        }
        showAlert(title: "Login to Claude",
                  message: "Run 'claude' in Terminal to authenticate.\n\nThis will open a browser to log in to your Anthropic account.")
    }

    private func downloadObsidian() {
        if let url = URL(string: "https://obsidian.md/download") {
            NSWorkspace.shared.open(url)
        }
        showAlert(title: "Download Obsidian",
                  message: "Download and install Obsidian from obsidian.md.\n\nAfter installation, create or open a vault.")
    }

    // MARK: - Publishing Actions

    private func setupPrivateVaultRepo() {
        let vaultPath = UserSettings.shared.obsidianVaultPath
        if vaultPath.isEmpty {
            showAlert(title: "Vault Path Required", message: "Please set your Obsidian vault path in Preferences first.")
            openPreferences()
            return
        }

        let expandedPath = NSString(string: vaultPath).expandingTildeInPath
        let hasGit = FileManager.default.fileExists(atPath: "\(expandedPath)/.git")

        let alert = NSAlert()
        alert.messageText = "Private Vault Repository"
        if hasGit {
            alert.informativeText = "Your vault is already a git repository.\n\nPath: \(vaultPath)"
            alert.addButton(withTitle: "Open in Finder")
            alert.addButton(withTitle: "Close")
        } else {
            alert.informativeText = """
            Initialize a private git repository for your vault?

            This will:
            1. Run 'git init' in your vault
            2. Create a .gitignore file
            3. You can then push to a private GitHub repo

            Path: \(vaultPath)
            """
            alert.addButton(withTitle: "Initialize")
            alert.addButton(withTitle: "Cancel")
        }

        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            if hasGit {
                NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: expandedPath)
            } else {
                initializeVaultRepo(path: expandedPath)
            }
        }
    }

    private func initializeVaultRepo(path: String) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            // Initialize git repo
            let initProcess = Process()
            initProcess.executableURL = URL(fileURLWithPath: "/usr/bin/git")
            initProcess.arguments = ["init"]
            initProcess.currentDirectoryURL = URL(fileURLWithPath: path)

            do {
                try initProcess.run()
                initProcess.waitUntilExit()

                // Create .gitignore
                let gitignore = """
                .obsidian/workspace.json
                .obsidian/workspace-mobile.json
                .trash/
                .DS_Store
                *.tmp
                """
                let gitignorePath = "\(path)/.gitignore"
                try gitignore.write(toFile: gitignorePath, atomically: true, encoding: .utf8)

                DispatchQueue.main.async {
                    self?.showAlert(title: "Repository Initialized",
                                   message: "Git repository initialized in your vault.\n\nTo push to GitHub:\n1. Create a private repo on GitHub\n2. Run: gh repo create my-vault --private --source=. --push\n\nOr use the GitHub Desktop app.")
                    self?.refreshStatus()
                }
            } catch {
                DispatchQueue.main.async {
                    self?.showAlert(title: "Initialization Failed", message: "Could not initialize git repository: \(error.localizedDescription)")
                }
            }
        }
    }

    private func setupPublicSharehubRepo() {
        let alert = NSAlert()
        alert.messageText = "Public Sharehub Repository"
        alert.informativeText = """
        The sharehub is where published notes are shared publicly via GitHub Pages.

        Setup options:
        1. Clone the template repository
        2. Set a custom sharehub path

        Default location: ~/Documents/sharehub
        """
        alert.addButton(withTitle: "Clone Template")
        alert.addButton(withTitle: "Set Custom Path")
        alert.addButton(withTitle: "Cancel")

        let response = alert.runModal()
        switch response {
        case .alertFirstButtonReturn:
            cloneSharehubTemplate()
        case .alertSecondButtonReturn:
            setCustomSharehubPath()
        default:
            break
        }
    }

    private func cloneSharehubTemplate() {
        let documentsPath = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents").path
        let sharehubPath = "\(documentsPath)/sharehub"

        if FileManager.default.fileExists(atPath: sharehubPath) {
            showAlert(title: "Sharehub Exists", message: "A sharehub directory already exists at:\n\(sharehubPath)\n\nPlease remove it first or use 'Set Custom Path'.")
            return
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
            process.arguments = ["clone", "https://github.com/ZorroCheng-MC/sharehub.git", sharehubPath]

            do {
                try process.run()
                process.waitUntilExit()

                if process.terminationStatus == 0 {
                    // Update settings
                    DispatchQueue.main.async {
                        UserSettings.shared.sharehubPath = sharehubPath
                        UserSettings.shared.save()
                        self?.showAlert(title: "Sharehub Cloned",
                                       message: "Sharehub template cloned to:\n\(sharehubPath)\n\nNext steps:\n1. Create your own public GitHub repo\n2. Update the remote: git remote set-url origin <your-repo>\n3. Enable GitHub Pages in repo settings")
                        self?.refreshStatus()
                    }
                } else {
                    DispatchQueue.main.async {
                        self?.showAlert(title: "Clone Failed", message: "Could not clone the sharehub template. Please check your internet connection.")
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self?.showAlert(title: "Clone Failed", message: "Error: \(error.localizedDescription)")
                }
            }
        }
    }

    private func setCustomSharehubPath() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "Select your sharehub directory"
        panel.prompt = "Select"

        if panel.runModal() == .OK, let url = panel.url {
            UserSettings.shared.sharehubPath = url.path
            UserSettings.shared.save()
            refreshStatus()
        }
    }

    func openPreferences() {
        NotificationCenter.default.post(name: NSNotification.Name("OpenPreferences"), object: nil)
    }

    // MARK: - Docker MCP Toolkit Setup


    // MARK: - MCP Servers Installation


    // MARK: - Claude MCP for Vault Setup


    // MARK: - GitHub PAT Setup


    func showTokenReadyPrompt() {
        let alert = NSAlert()
        alert.messageText = "Complete Token Creation"
        alert.informativeText = """
        A browser window has opened to GitHub's token creation page.

        Please complete these steps:
        1. Verify your identity (2FA/passkey)
        2. Review the token settings
        3. Click "Generate token"
        4. Copy the generated token

        When you have copied your token, click "I Have My Token" below.
        """
        alert.addButton(withTitle: "I Have My Token")
        alert.addButton(withTitle: "Cancel")

        if alert.runModal() == .alertFirstButtonReturn {
            promptForGitHubToken()
        }
    }

    func promptForGitHubToken() {
        let alert = NSAlert()
        alert.messageText = "Enter GitHub Personal Access Token"
        alert.informativeText = "Paste your GitHub PAT below. It will be securely stored in Docker MCP secrets."

        let inputField = NSTextField(frame: NSRect(x: 0, y: 0, width: 400, height: 24))
        inputField.placeholderString = "ghp_xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
        alert.accessoryView = inputField

        alert.addButton(withTitle: "Save Token")
        alert.addButton(withTitle: "Cancel")

        // Make the text field the first responder
        alert.window.initialFirstResponder = inputField

        guard alert.runModal() == .alertFirstButtonReturn else { return }

        let token = inputField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)

        if token.isEmpty {
            showAlert(title: "No Token Entered", message: "Please enter a valid GitHub Personal Access Token.")
            return
        }

        // Validate token format (basic check)
        if !token.hasPrefix("ghp_") && !token.hasPrefix("github_pat_") && token.count < 20 {
            let confirmAlert = NSAlert()
            confirmAlert.messageText = "Token Format Warning"
            confirmAlert.informativeText = "This doesn't look like a standard GitHub PAT (usually starts with 'ghp_' or 'github_pat_').\n\nDo you want to use it anyway?"
            confirmAlert.addButton(withTitle: "Use Anyway")
            confirmAlert.addButton(withTitle: "Cancel")

            guard confirmAlert.runModal() == .alertFirstButtonReturn else { return }
        }

        // Save the token to Docker MCP
        taskActionButtons[8].isEnabled = false
        taskActionButtons[8].title = "..."

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var success = false
            var errorMsg = ""

            // Find docker path
            let dockerPaths = [
                "/usr/local/bin/docker",
                "/opt/homebrew/bin/docker",
                "/Applications/Docker.app/Contents/Resources/bin/docker"
            ]

            var dockerPath: String? = nil
            for path in dockerPaths {
                if FileManager.default.fileExists(atPath: path) {
                    dockerPath = path
                    break
                }
            }

            guard let foundDockerPath = dockerPath else {
                DispatchQueue.main.async {
                    self?.taskActionButtons[8].isEnabled = true
                    self?.taskActionButtons[8].title = "Setup"
                    self?.showAlert(title: "Docker Not Found", message: "Could not find Docker CLI.")
                }
                return
            }

            do {
                // Set the GitHub PAT in Docker MCP secrets
                let process = Process()
                process.executableURL = URL(fileURLWithPath: foundDockerPath)
                process.arguments = ["mcp", "secret", "set", "github.personal_access_token=\(token)"]

                let outputPipe = Pipe()
                process.standardOutput = outputPipe
                process.standardError = outputPipe

                try process.run()
                process.waitUntilExit()
                success = process.terminationStatus == 0

                if !success {
                    errorMsg = String(data: outputPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "Unknown error"
                }

                // Enable the github-official server if not already enabled
                if success {
                    let enableProcess = Process()
                    enableProcess.executableURL = URL(fileURLWithPath: foundDockerPath)
                    enableProcess.arguments = ["mcp", "server", "enable", "github-official"]
                    try enableProcess.run()
                    enableProcess.waitUntilExit()
                }
            } catch {
                success = false
                errorMsg = error.localizedDescription
            }

            DispatchQueue.main.async {
                self?.taskActionButtons[8].isEnabled = true
                self?.taskActionButtons[8].title = "Setup"

                if success {
                    self?.showAlert(title: "GitHub PAT Configured!",
                                   message: "Your GitHub Personal Access Token has been saved to Docker MCP.\n\nThe 'github-official' MCP server is now configured.")
                    self?.refreshStatus()
                } else {
                    self?.showAlert(title: "Configuration Failed",
                                   message: "Could not save the GitHub PAT.\n\nError: \(errorMsg)\n\nYou can manually run:\ndocker mcp secret set github.personal_access_token=<your-token>")
                }
            }
        }
    }

    // MARK: - Obsidian REST API Setup

    /// Sync the API key from Obsidian plugin to Docker MCP secret (for key mismatch recovery)


    // MARK: - Plugin Installation Helper

    private func installNextPlugin(missingPlugins: [(id: String, name: String)], index: Int) {
        guard index < missingPlugins.count else { return }

        let plugin = missingPlugins[index]

        // Open Obsidian to the plugin page
        if let url = URL(string: "obsidian://show-plugin?id=\(plugin.id)") {
            NSWorkspace.shared.open(url)
        }

        // If there are more plugins, show a dialog to continue
        if index + 1 < missingPlugins.count {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                let remaining = missingPlugins[(index + 1)...].map { $0.name }.joined(separator: ", ")
                let alert = NSAlert()
                alert.messageText = "Install & Enable Plugin"
                alert.informativeText = "1. Click 'Install' in Obsidian for '\(plugin.name)'\n2. Click 'Enable' to activate the plugin\n\nThen click 'Next' to install:\n\(remaining)"
                alert.addButton(withTitle: "Next")
                alert.addButton(withTitle: "Done (I'll install rest manually)")

                if alert.runModal() == .alertFirstButtonReturn {
                    self?.installNextPlugin(missingPlugins: missingPlugins, index: index + 1)
                }
            }
        } else {
            // Last plugin - remind to enable
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                let alert = NSAlert()
                alert.messageText = "Install & Enable Plugin"
                alert.informativeText = "1. Click 'Install' in Obsidian for '\(plugin.name)'\n2. Click 'Enable' to activate the plugin\n\nAfter enabling, click 'Done' and then 'Refresh' in DoubleCopy."
                alert.addButton(withTitle: "Done")

                alert.runModal()
                self?.refreshStatus()
            }
        }
    }

    // MARK: - Vault Manager Skill Installation


    func showAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .informational
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    @objc func skipSetup() {
        let alert = NSAlert()
        alert.messageText = "Skip Setup?"
        alert.informativeText = "DoubleCopy may not work correctly without all prerequisites. You can check prerequisites anytime from the menu bar."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Skip Anyway")
        alert.addButton(withTitle: "Cancel")

        if alert.runModal() == .alertFirstButtonReturn {
            UserSettings.shared.setupSkipped = true
            UserSettings.shared.save()
            window?.close()
            NSApp.stopModal(withCode: .cancel)
        }
    }

    @objc func continueSetup() {
        UserSettings.shared.setupSkipped = false
        UserSettings.shared.save()
        window?.close()
        NSApp.stopModal(withCode: .OK)
    }

    // MARK: - Installation Mode Toggle

    @objc func toggleInstallationMode() {
        if installationMode == .manual {
            // Switch to auto mode - start auto installation
            startAutoInstallation()
        } else {
            // Switch back to manual mode - cancel auto installation
            cancelAutoInstallation()
        }
    }

    private func updateModeUI() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            switch self.installationMode {
            case .manual:
                self.modeToggleButton.title = "🚀 Auto Install"
                self.autoProgressLabel.stringValue = "Click to run full automated setup"
                self.autoProgressLabel.textColor = .secondaryLabelColor
                // Enable all individual Fix buttons
                for button in self.taskActionButtons {
                    button.isHidden = false
                }
            case .automatic:
                self.modeToggleButton.title = "🔧 Manual Mode"

                switch self.autoInstallerState {
                case .idle:
                    self.autoProgressLabel.stringValue = "Ready to start..."
                case .running(let step):
                    self.autoProgressLabel.stringValue = "⏳ \(step)"
                    self.autoProgressLabel.textColor = .systemBlue
                case .waitingForUser(let action):
                    self.autoProgressLabel.stringValue = "⏸ Waiting: \(action)"
                    self.autoProgressLabel.textColor = .systemOrange
                case .completed:
                    self.autoProgressLabel.stringValue = "✅ Setup complete!"
                    self.autoProgressLabel.textColor = .systemGreen
                case .failed(let error):
                    self.autoProgressLabel.stringValue = "❌ \(error)"
                    self.autoProgressLabel.textColor = .systemRed
                }
                // Hide individual Fix buttons during auto install (except for user actions)
                // But keep them visible so user can see progress
            }
        }
    }

    // MARK: - Auto Installation

    private func startAutoInstallation() {
        let status = PrerequisiteChecker.shared.checkAll()
        currentStatus = status

        // Switch to auto mode
        installationMode = .automatic
        autoInstallerState = .running(step: "Starting installation...")
        updateModeUI()

        // Run auto installation in background
        autoInstallTask = DispatchWorkItem { [weak self] in
            self?.runAutoInstallation()
        }

        DispatchQueue.global(qos: .userInitiated).async(execute: autoInstallTask!)
    }

    private func cancelAutoInstallation() {
        autoInstallTask?.cancel()
        autoInstallTask = nil
        installationMode = .manual
        autoInstallerState = .idle
        updateModeUI()
        refreshStatus()
    }

    private func runAutoInstallation() {
        // Step 1: Node.js
        updateAutoProgress("Checking Node.js...")
        if !(currentStatus?.nodeJS ?? false) {
            // Check if Homebrew is installed
            if !FileManager.default.fileExists(atPath: "/opt/homebrew/bin/brew") &&
               !FileManager.default.fileExists(atPath: "/usr/local/bin/brew") {
                updateAutoProgress("Installing Homebrew...")
                runShellCommand("/bin/bash -c \"$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)\"")
            }
            updateAutoProgress("Installing Node.js via Homebrew...")
            runShellCommand("brew install node")
        }

        if autoInstallTask?.isCancelled == true { return }

        // Step 2: Python + anthropic SDK
        updateAutoProgress("Checking Python 3...")
        let pythonStatus = currentStatus?.python ?? .notInstalled
        if !pythonStatus.passed {
            if case .notInstalled = pythonStatus {
                // macOS 12.3+ should have Python 3 — try xcode CLT python or brew
                updateAutoProgress("Installing Python 3...")
                runShellCommand("brew install python3")
            }
            updateAutoProgress("Installing anthropic SDK...")
            runShellCommand("pip3 install anthropic")
        }

        if autoInstallTask?.isCancelled == true { return }

        // Step 3: kf CLI
        updateAutoProgress("Installing kf CLI...")
        if !(currentStatus?.kfCli.passed ?? false) {
            runShellCommand("npm install -g kf-cli")
            // Verify installation
            sleep(2)
            if !PrerequisiteChecker.shared.checkKfCli().passed {
                autoInstallerState = .failed(error: "kf CLI installation failed")
                updateModeUI()
                return
            }
        }

        if autoInstallTask?.isCancelled == true { return }

        // Step 4: Obsidian
        updateAutoProgress("Checking Obsidian...")
        if !(currentStatus?.obsidianApp ?? false) {
            DispatchQueue.main.async {
                if let url = URL(string: "https://obsidian.md/download") {
                    NSWorkspace.shared.open(url)
                }
            }
            setWaitingState("Install Obsidian from browser")
            waitForCondition {
                PrerequisiteChecker.shared.checkObsidianApp()
            }
        }

        if autoInstallTask?.isCancelled == true { return }

        // Step 5: Detect and confirm vault path
        updateAutoProgress("Detecting Obsidian vaults...")
        let detectedVaults = detectObsidianVaults()
        if UserSettings.shared.obsidianVaultPath.isEmpty && !detectedVaults.isEmpty {
            DispatchQueue.main.async { [weak self] in
                self?.promptVaultSelection(vaults: detectedVaults)
            }
            setWaitingState("Select your Obsidian vault")
            waitForCondition {
                !UserSettings.shared.obsidianVaultPath.isEmpty
            }
        }

        if autoInstallTask?.isCancelled == true { return }

        // Step 6: Generate capture script
        updateAutoProgress("Generating capture script...")
        DispatchQueue.main.async {
            (NSApp.delegate as? AppDelegate)?.installCaptureScript()
        }

        // Done!
        autoInstallerState = .completed
        updateModeUI()
        DispatchQueue.main.async { [weak self] in
            self?.refreshStatus()
            self?.showAlert(title: "Auto Install Complete!",
                           message: "All prerequisites have been installed.\n\nClick Continue to start DoubleCopy.")
        }
    }

    private func updateAutoProgress(_ step: String) {
        autoInstallerState = .running(step: step)
        updateModeUI()
    }

    private func setWaitingState(_ action: String) {
        autoInstallerState = .waitingForUser(action: action)
        updateModeUI()
    }

    private func waitForCondition(_ condition: @escaping () -> Bool, timeout: TimeInterval = 300) {
        let startTime = Date()
        while !condition() && autoInstallTask?.isCancelled != true {
            if Date().timeIntervalSince(startTime) > timeout {
                autoInstallerState = .failed(error: "Timeout waiting for condition")
                updateModeUI()
                return
            }
            sleep(2)
            DispatchQueue.main.async { [weak self] in
                self?.refreshStatus()
            }
        }
    }

    private func runCommand(_ path: String, arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
        process.waitUntilExit()
    }

    private func runShellCommand(_ command: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-l", "-c", command]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
        process.waitUntilExit()
    }

    // MARK: - Vault Detection

    private func detectObsidianVaults() -> [String] {
        var vaults: [String] = []
        let homeDir = FileManager.default.homeDirectoryForCurrentUser.path

        // Common locations to check
        let searchPaths = [
            "\(homeDir)/Documents/Obsidian",
            "\(homeDir)/Documents",
            "\(homeDir)/Obsidian",
            "\(homeDir)"
        ]

        for searchPath in searchPaths {
            if let contents = try? FileManager.default.contentsOfDirectory(atPath: searchPath) {
                for item in contents {
                    let fullPath = "\(searchPath)/\(item)"
                    let obsidianPath = "\(fullPath)/.obsidian"
                    if FileManager.default.fileExists(atPath: obsidianPath) {
                        vaults.append(fullPath)
                    }
                }
            }
        }

        // Check iCloud
        let iCloudPath = "\(homeDir)/Library/Mobile Documents/iCloud~md~obsidian/Documents"
        if let contents = try? FileManager.default.contentsOfDirectory(atPath: iCloudPath) {
            for item in contents {
                let fullPath = "\(iCloudPath)/\(item)"
                let obsidianPath = "\(fullPath)/.obsidian"
                if FileManager.default.fileExists(atPath: obsidianPath) {
                    vaults.append(fullPath)
                }
            }
        }

        return Array(Set(vaults)).sorted()  // Remove duplicates and sort
    }

    private func promptVaultSelection(vaults: [String]) {
        let alert = NSAlert()
        alert.messageText = "Select Your Obsidian Vault"
        alert.informativeText = "We detected the following vaults. Select one to use with DoubleCopy:"

        // Create a popup button for vault selection
        let popup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 400, height: 28))
        for vault in vaults {
            let displayName = (vault as NSString).lastPathComponent
            popup.addItem(withTitle: "\(displayName) (\(vault))")
        }
        popup.addItem(withTitle: "Browse for other...")

        alert.accessoryView = popup
        alert.addButton(withTitle: "Select")
        alert.addButton(withTitle: "Cancel")

        if alert.runModal() == .alertFirstButtonReturn {
            let selectedIndex = popup.indexOfSelectedItem
            if selectedIndex < vaults.count {
                UserSettings.shared.obsidianVaultPath = vaults[selectedIndex]
                UserSettings.shared.save()
            } else {
                // Browse for other
                let panel = NSOpenPanel()
                panel.canChooseFiles = false
                panel.canChooseDirectories = true
                panel.allowsMultipleSelection = false
                panel.message = "Select your Obsidian vault directory"

                if panel.runModal() == .OK, let url = panel.url {
                    UserSettings.shared.obsidianVaultPath = url.path
                    UserSettings.shared.save()
                }
            }
        }
    }

    // MARK: - Obsidian Plugin Auto-Installation


    private func downloadPluginFromGitHub(owner: String, repo: String, destPath: String) {
        // Get latest release info
        let apiUrl = "https://api.github.com/repos/\(owner)/\(repo)/releases/latest"

        guard let url = URL(string: apiUrl),
              let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let assets = json["assets"] as? [[String: Any]] else {
            return
        }

        // Download main.js, manifest.json, styles.css
        let filesToDownload = ["main.js", "manifest.json", "styles.css"]

        for asset in assets {
            guard let name = asset["name"] as? String,
                  filesToDownload.contains(name),
                  let downloadUrl = asset["browser_download_url"] as? String,
                  let fileUrl = URL(string: downloadUrl) else {
                continue
            }

            if let fileData = try? Data(contentsOf: fileUrl) {
                let filePath = "\(destPath)/\(name)"
                try? fileData.write(to: URL(fileURLWithPath: filePath))
            }
        }
    }

    private func enablePluginsInConfig(plugins: [String], vaultPath: String) {
        let configPath = "\(vaultPath)/.obsidian/community-plugins.json"
        var enabledPlugins: [String] = []

        // Read existing config
        if let data = try? Data(contentsOf: URL(fileURLWithPath: configPath)),
           let existing = try? JSONSerialization.jsonObject(with: data) as? [String] {
            enabledPlugins = existing
        }

        // Add new plugins
        for plugin in plugins {
            if !enabledPlugins.contains(plugin) {
                enabledPlugins.append(plugin)
            }
        }

        // Write updated config
        if let data = try? JSONSerialization.data(withJSONObject: enabledPlugins, options: .prettyPrinted) {
            try? data.write(to: URL(fileURLWithPath: configPath))
        }
    }

}

// MARK: - Preferences Window Controller

class PreferencesWindowController: NSWindowController {
    private var agentPopup: NSPopUpButton!
    private var vaultPathField: NSTextField!
    private var sensitivityPopup: NSPopUpButton!

    convenience init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 650, height: 310),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "DoubleCopy Preferences"
        window.center()
        self.init(window: window)
        setupUI()
    }

    private func setupUI() {
        guard let contentView = window?.contentView else { return }

        // CLI Agent Selection
        let agentLabel = NSTextField(labelWithString: "AI CLI Agent:")
        agentLabel.frame = NSRect(x: 20, y: 250, width: 120, height: 20)
        contentView.addSubview(agentLabel)

        agentPopup = NSPopUpButton(frame: NSRect(x: 150, y: 245, width: 200, height: 28))
        for agent in CLIAgent.allCases {
            let item = NSMenuItem(title: agent.rawValue, action: nil, keyEquivalent: "")
            item.isEnabled = agent.isAvailable
            if !agent.isAvailable {
                item.title = "\(agent.rawValue) (Coming Soon)"
            }
            agentPopup.menu?.addItem(item)
        }
        agentPopup.selectItem(at: CLIAgent.allCases.firstIndex(of: UserSettings.shared.selectedAgent) ?? 0)
        contentView.addSubview(agentPopup)

        // Future notice
        let futureLabel = NSTextField(labelWithString: "More CLI agents coming soon: Gemini, Codex, Qwen")
        futureLabel.font = NSFont.systemFont(ofSize: 11)
        futureLabel.textColor = .secondaryLabelColor
        futureLabel.frame = NSRect(x: 150, y: 220, width: 280, height: 16)
        contentView.addSubview(futureLabel)

        // Vault Path - only show if Obsidian is installed
        let vaultLabel = NSTextField(labelWithString: "Obsidian Vault:")
        vaultLabel.frame = NSRect(x: 20, y: 180, width: 120, height: 20)
        contentView.addSubview(vaultLabel)

        // Check if Obsidian is installed
        let obsidianInstalled = PrerequisiteChecker.shared.checkObsidianApp()

        if obsidianInstalled {
            vaultPathField = NSTextField(frame: NSRect(x: 150, y: 177, width: 400, height: 24))
            vaultPathField.stringValue = UserSettings.shared.obsidianVaultPath
            vaultPathField.placeholderString = "~/Documents/Obsidian/MyVault"
            vaultPathField.lineBreakMode = .byTruncatingMiddle
            contentView.addSubview(vaultPathField)

            let browseButton = NSButton(title: "Browse...", target: self, action: #selector(browseVault))
            browseButton.bezelStyle = .rounded
            browseButton.frame = NSRect(x: 555, y: 175, width: 80, height: 28)
            contentView.addSubview(browseButton)
        } else {
            // Show message that Obsidian is not installed
            vaultPathField = NSTextField(frame: NSRect(x: 0, y: 0, width: 0, height: 0)) // Hidden placeholder
            let notInstalledLabel = NSTextField(labelWithString: "Obsidian not installed. Install from obsidian.md")
            notInstalledLabel.font = NSFont.systemFont(ofSize: 12)
            notInstalledLabel.textColor = .systemOrange
            notInstalledLabel.frame = NSRect(x: 150, y: 180, width: 350, height: 20)
            contentView.addSubview(notInstalledLabel)

            let downloadButton = NSButton(title: "Download Obsidian", target: self, action: #selector(openObsidianDownload))
            downloadButton.bezelStyle = .rounded
            downloadButton.frame = NSRect(x: 505, y: 175, width: 130, height: 28)
            contentView.addSubview(downloadButton)
        }

        // Double-Copy Sensitivity
        let sensitivityLabel = NSTextField(labelWithString: "Detection Speed:")
        sensitivityLabel.frame = NSRect(x: 20, y: 130, width: 120, height: 20)
        contentView.addSubview(sensitivityLabel)

        sensitivityPopup = NSPopUpButton(frame: NSRect(x: 150, y: 125, width: 250, height: 28))
        for sensitivity in DoubleCopySensitivity.allCases {
            sensitivityPopup.addItem(withTitle: sensitivity.description)
        }
        sensitivityPopup.selectItem(at: DoubleCopySensitivity.allCases.firstIndex(of: UserSettings.shared.doubleCopySensitivity) ?? 1)
        contentView.addSubview(sensitivityPopup)

        let sensitivityHint = NSTextField(labelWithString: "How quickly you need to double-copy to trigger capture")
        sensitivityHint.font = NSFont.systemFont(ofSize: 11)
        sensitivityHint.textColor = .secondaryLabelColor
        sensitivityHint.frame = NSRect(x: 150, y: 100, width: 350, height: 16)
        contentView.addSubview(sensitivityHint)

        // Save button
        let saveButton = NSButton(title: "Save", target: self, action: #selector(savePreferences))
        saveButton.bezelStyle = .rounded
        saveButton.keyEquivalent = "\r"
        saveButton.frame = NSRect(x: 550, y: 15, width: 85, height: 32)
        contentView.addSubview(saveButton)
    }

    @objc func browseVault() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "Select your Obsidian vault folder"

        if panel.runModal() == .OK, let url = panel.url {
            vaultPathField.stringValue = url.path
        }
    }

    @objc func savePreferences() {
        UserSettings.shared.selectedAgent = CLIAgent.allCases[agentPopup.indexOfSelectedItem]
        // Only save vault path if Obsidian is installed (vaultPathField is visible)
        if !vaultPathField.stringValue.isEmpty || vaultPathField.frame.width > 0 {
            UserSettings.shared.obsidianVaultPath = vaultPathField.stringValue
        }
        // Save sensitivity setting
        UserSettings.shared.doubleCopySensitivity = DoubleCopySensitivity.allCases[sensitivityPopup.indexOfSelectedItem]
        UserSettings.shared.save()
        window?.close()
    }

    @objc func openObsidianDownload() {
        if let url = URL(string: "https://obsidian.md/download") {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - Floating HUD Notification

class NotificationHUD {
    static let shared = NotificationHUD()

    private var hudPanel: NSPanel?
    private var dismissTimer: Timer?

    enum HUDType {
        case processing
        case success
        case error
        case info

        var backgroundColor: NSColor {
            switch self {
            case .processing: return NSColor(calibratedRed: 0.2, green: 0.4, blue: 0.8, alpha: 0.95)
            case .success: return NSColor(calibratedRed: 0.2, green: 0.6, blue: 0.3, alpha: 0.95)
            case .error: return NSColor(calibratedRed: 0.8, green: 0.2, blue: 0.2, alpha: 0.95)
            case .info: return NSColor(calibratedRed: 0.3, green: 0.3, blue: 0.35, alpha: 0.95)
            }
        }

        var icon: String {
            switch self {
            case .processing: return "⏳"
            case .success: return "✅"
            case .error: return "❌"
            case .info: return "ℹ️"
            }
        }
    }

    func show(title: String, message: String, type: HUDType = .info, duration: TimeInterval = 3.0) {
        // Always dispatch async to avoid potential deadlocks, but with high priority
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            // Clean up existing HUD safely
            self.dismissTimer?.invalidate()
            self.dismissTimer = nil
            if let existingPanel = self.hudPanel {
                existingPanel.orderOut(nil)
            }
            self.hudPanel = nil

            // Create panel dimensions
            let windowWidth: CGFloat = 320
            let windowHeight: CGFloat = 70

            // Position at top center of main screen
            guard let screen = NSScreen.main else { return }
            let screenFrame = screen.visibleFrame
            let x = screenFrame.midX - windowWidth / 2
            let y = screenFrame.maxY - windowHeight - 10

            let windowRect = NSRect(x: x, y: y, width: windowWidth, height: windowHeight)

            // Use NSPanel for non-activating floating window
            let panel = NSPanel(
                contentRect: windowRect,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )

            panel.level = .floating
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
            panel.collectionBehavior = [.canJoinAllSpaces, .transient]
            panel.ignoresMouseEvents = true
            panel.isReleasedWhenClosed = false
            panel.hidesOnDeactivate = false

            // Create content view with rounded corners
            let contentView = NSView(frame: NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight))
            contentView.wantsLayer = true
            contentView.layer?.backgroundColor = type.backgroundColor.cgColor
            contentView.layer?.cornerRadius = 12

            // Icon label
            let iconLabel = NSTextField(labelWithString: type.icon)
            iconLabel.font = NSFont.systemFont(ofSize: 28)
            iconLabel.frame = NSRect(x: 15, y: 15, width: 40, height: 40)
            iconLabel.alignment = .center
            contentView.addSubview(iconLabel)

            // Title label
            let titleLabel = NSTextField(labelWithString: title)
            titleLabel.font = NSFont.boldSystemFont(ofSize: 14)
            titleLabel.textColor = .white
            titleLabel.frame = NSRect(x: 60, y: 38, width: windowWidth - 75, height: 20)
            titleLabel.isBezeled = false
            titleLabel.drawsBackground = false
            titleLabel.isEditable = false
            titleLabel.isSelectable = false
            contentView.addSubview(titleLabel)

            // Message label
            let messageLabel = NSTextField(labelWithString: message)
            messageLabel.font = NSFont.systemFont(ofSize: 12)
            messageLabel.textColor = NSColor.white.withAlphaComponent(0.9)
            messageLabel.frame = NSRect(x: 60, y: 12, width: windowWidth - 75, height: 24)
            messageLabel.isBezeled = false
            messageLabel.drawsBackground = false
            messageLabel.isEditable = false
            messageLabel.isSelectable = false
            messageLabel.lineBreakMode = .byTruncatingTail
            contentView.addSubview(messageLabel)

            panel.contentView = contentView

            // Store reference before showing
            self.hudPanel = panel

            // Show panel (no animation to avoid crashes)
            panel.orderFrontRegardless()

            // Play sound for success/error
            if type == .success || type == .error {
                NSSound(named: NSSound.Name(type == .success ? "Glass" : "Basso"))?.play()
            }

            // Auto dismiss with timer
            self.dismissTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
                self?.dismiss()
            }
        }
    }

    func dismiss() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.dismissTimer?.invalidate()
            self.dismissTimer = nil
            if let panel = self.hudPanel {
                panel.orderOut(nil)
            }
            self.hudPanel = nil
        }
    }

    func update(message: String) {
        DispatchQueue.main.async { [weak self] in
            guard let contentView = self?.hudPanel?.contentView,
                  contentView.subviews.count >= 3,
                  let messageLabel = contentView.subviews[2] as? NSTextField else { return }
            messageLabel.stringValue = message
        }
    }
}

// MARK: - Queue Monitor

protocol QueueMonitorDelegate: AnyObject {
    func queueMonitor(_ monitor: QueueMonitor, didDetectNewItems count: Int)
    func queueMonitor(_ monitor: QueueMonitor, didStartProcessing itemCount: Int)
    func queueMonitor(_ monitor: QueueMonitor, didUpdateProgress current: Int, total: Int, currentItem: String)
    func queueMonitor(_ monitor: QueueMonitor, didFinishProcessing success: Bool, processed: Int, failed: Int)
    func queueMonitorLog(_ monitor: QueueMonitor, message: String)
}

class QueueMonitor {
    weak var delegate: QueueMonitorDelegate?

    private var directoryMonitor: DispatchSourceFileSystemObject?
    private var fileDescriptor: Int32 = -1
    private var isMonitoring = false
    private var isProcessing = false
    private var lastKnownCount: Int = 0
    private var pollTimer: Timer?

    // Polling interval for checking queue (backup for FSEvents)
    private let pollInterval: TimeInterval = 10.0  // Check every 10 seconds

    var queueDirectory: URL? {
        let vaultPath = UserSettings.shared.obsidianVaultPath
        guard !vaultPath.isEmpty else { return nil }
        let expandedPath = NSString(string: vaultPath).expandingTildeInPath
        let queuePath = UserSettings.shared.queueSettings.queueDirPath
        return URL(fileURLWithPath: expandedPath).appendingPathComponent(queuePath)
    }

    init() {
        lastKnownCount = UserSettings.shared.queueSettings.lastQueueCount
    }

    func start() {
        guard UserSettings.shared.queueSettings.enabled else {
            log("Queue monitoring disabled in settings")
            return
        }

        guard let queueDir = queueDirectory else {
            log("Queue directory not configured (vault path not set)")
            return
        }

        log("Starting queue monitor for: \(queueDir.path)")

        // Start file system monitoring
        startDirectoryMonitor(for: queueDir)

        // Also start polling as backup (FSEvents can miss some changes)
        startPolling()

        // Check immediately on start
        checkQueueDirectory()
    }

    func stop() {
        stopDirectoryMonitor()
        stopPolling()
        isMonitoring = false
        log("Queue monitor stopped")
    }

    // MARK: - Directory Monitoring (FSEvents via DispatchSource)

    private func startDirectoryMonitor(for directory: URL) {
        // Ensure directory exists
        if !FileManager.default.fileExists(atPath: directory.path) {
            log("Queue directory doesn't exist yet: \(directory.path)")
            // Still start polling - directory might be created after git pull
            return
        }

        fileDescriptor = open(directory.path, O_EVTONLY)
        guard fileDescriptor >= 0 else {
            log("Failed to open directory for monitoring: \(directory.path)")
            return
        }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fileDescriptor,
            eventMask: [.write, .extend, .rename, .delete],
            queue: DispatchQueue.global(qos: .utility)
        )

        source.setEventHandler { [weak self] in
            self?.handleDirectoryChange()
        }

        source.setCancelHandler { [weak self] in
            if let fd = self?.fileDescriptor, fd >= 0 {
                close(fd)
            }
            self?.fileDescriptor = -1
        }

        directoryMonitor = source
        source.resume()
        isMonitoring = true
        log("Directory monitor started")
    }

    private func stopDirectoryMonitor() {
        directoryMonitor?.cancel()
        directoryMonitor = nil
    }

    private func handleDirectoryChange() {
        // Debounce rapid changes
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.checkQueueDirectory()
        }
    }

    // MARK: - Polling (Backup)

    private func startPolling() {
        stopPolling()
        pollTimer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            self?.checkQueueDirectory()
        }
        RunLoop.current.add(pollTimer!, forMode: .common)
    }

    private func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    // MARK: - Queue Checking

    func checkQueueDirectory() {
        guard !isProcessing else {
            log("Already processing, skipping check")
            return
        }

        guard let queueDir = queueDirectory else { return }

        // Count JSON files (excluding README)
        let itemCount = countQueueItems(in: queueDir)

        if itemCount > 0 && itemCount != lastKnownCount {
            log("Queue changed: \(lastKnownCount) -> \(itemCount) items")
            lastKnownCount = itemCount

            // Update settings
            UserSettings.shared.queueSettings.lastQueueCount = itemCount
            UserSettings.shared.save()

            // Notify delegate
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.delegate?.queueMonitor(self, didDetectNewItems: itemCount)
            }

            // Auto-process if enabled
            if UserSettings.shared.queueSettings.triggerMode == .automatic ||
               UserSettings.shared.queueSettings.triggerMode == .gitPull {
                processQueue()
            }
        } else if itemCount == 0 && lastKnownCount > 0 {
            log("Queue is now empty")
            lastKnownCount = 0
            UserSettings.shared.queueSettings.lastQueueCount = 0
            UserSettings.shared.save()
        }
    }

    private func countQueueItems(in directory: URL) -> Int {
        guard FileManager.default.fileExists(atPath: directory.path) else { return 0 }

        do {
            let contents = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            return contents.filter { $0.pathExtension == "json" && $0.lastPathComponent != "README.md" }.count
        } catch {
            log("Error reading queue directory: \(error.localizedDescription)")
            return 0
        }
    }

    // MARK: - Queue Processing

    func processQueue() {
        guard !isProcessing else {
            log("Already processing queue")
            return
        }

        guard let queueDir = queueDirectory else {
            log("Queue directory not configured")
            return
        }

        let itemCount = countQueueItems(in: queueDir)
        guard itemCount > 0 else {
            log("No items to process")
            return
        }

        isProcessing = true
        log("Starting queue processing: \(itemCount) items")

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.delegate?.queueMonitor(self, didStartProcessing: itemCount)
        }

        // Run process-queue.sh in background
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.runProcessQueueScript { success, processed, failed in
                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    self.isProcessing = false

                    // Update last processed time
                    UserSettings.shared.queueSettings.lastProcessed = Date()
                    UserSettings.shared.queueSettings.lastQueueCount = self.countQueueItems(in: queueDir)
                    UserSettings.shared.save()

                    self.delegate?.queueMonitor(self, didFinishProcessing: success, processed: processed, failed: failed)
                    self.log("Queue processing finished: \(processed) processed, \(failed) failed")
                }
            }
        }
    }

    private func runProcessQueueScript(completion: @escaping (Bool, Int, Int) -> Void) {
        let scriptPath = AppConfig.doubleCopyDir.appendingPathComponent("process-queue.sh")

        // Check if script exists
        guard FileManager.default.fileExists(atPath: scriptPath.path) else {
            log("process-queue.sh not found at: \(scriptPath.path)")
            completion(false, 0, 0)
            return
        }

        // Count total items for progress tracking
        let totalItems = countQueueItems(in: queueDirectory!)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [scriptPath.path]
        process.currentDirectoryURL = URL(fileURLWithPath: NSString(string: UserSettings.shared.obsidianVaultPath).expandingTildeInPath)

        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        // Track progress
        var currentItem = 0
        var processedCount = 0
        var failedCount = 0
        var fullOutput = ""

        // Read output asynchronously for real-time updates
        outputPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let output = String(data: data, encoding: .utf8) else { return }

            fullOutput += output

            // Parse lines for progress updates
            let lines = output.components(separatedBy: "\n")
            for line in lines {
                // Detect "=== Processing: filename ===" pattern
                if line.contains("=== Processing:") {
                    currentItem += 1
                    // Extract filename
                    let filename = line.replacingOccurrences(of: "=== Processing: ", with: "")
                        .replacingOccurrences(of: " ===", with: "")
                        .trimmingCharacters(in: .whitespaces)

                    self?.log("Processing item \(currentItem)/\(totalItems): \(filename)")

                    DispatchQueue.main.async { [weak self] in
                        guard let self = self else { return }
                        self.delegate?.queueMonitor(self, didUpdateProgress: currentItem, total: totalItems, currentItem: filename)
                    }
                }
                // Detect success/failure
                else if line.contains("Success!") {
                    processedCount += 1
                }
                else if line.contains("Failed to process") {
                    failedCount += 1
                }
            }
        }

        do {
            try process.run()

            // Wait for completion in background
            process.waitUntilExit()

            // Clean up handler
            outputPipe.fileHandleForReading.readabilityHandler = nil

            // Parse final counts from full output if not captured
            if processedCount == 0 && failedCount == 0 {
                if let processedMatch = fullOutput.range(of: "Processed: (\\d+)", options: .regularExpression) {
                    let numStr = fullOutput[processedMatch].replacingOccurrences(of: "Processed: ", with: "")
                    processedCount = Int(numStr) ?? 0
                }
                if let failedMatch = fullOutput.range(of: "Failed: (\\d+)", options: .regularExpression) {
                    let numStr = fullOutput[failedMatch].replacingOccurrences(of: "Failed: ", with: "")
                    failedCount = Int(numStr) ?? 0
                }
            }

            let success = process.terminationStatus == 0
            completion(success, processedCount, failedCount)
        } catch {
            log("Error running process-queue.sh: \(error.localizedDescription)")
            outputPipe.fileHandleForReading.readabilityHandler = nil
            completion(false, 0, 0)
        }
    }

    // MARK: - Logging

    private func log(_ message: String) {
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let logMessage = "[\(timestamp)] [QueueMonitor] \(message)"
        print(logMessage)

        // Write to log file
        let logFile = AppConfig.doubleCopyDir.appendingPathComponent("queue-monitor.log")
        if let data = "\(logMessage)\n".data(using: .utf8) {
            if FileManager.default.fileExists(atPath: logFile.path) {
                if let handle = try? FileHandle(forWritingTo: logFile) {
                    handle.seekToEndOfFile()
                    handle.write(data)
                    handle.closeFile()
                }
            } else {
                try? data.write(to: logFile)
            }
        }

        // Notify delegate
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.delegate?.queueMonitorLog(self, message: message)
        }
    }
}

// MARK: - App Delegate

class AppDelegate: NSObject, NSApplicationDelegate, QueueMonitorDelegate {
    var statusItem: NSStatusItem?
    var isRunning = true
    var isProcessing = false  // Track when AI is processing a capture
    var isProcessingQueue = false  // Track when processing queue items
    var watcherTimer: Timer?
    var prerequisitesWindow: PrerequisitesWindowController?
    var preferencesWindow: PreferencesWindowController?
    var queueMonitor: QueueMonitor?  // Queue monitoring for GitHub Actions
    var pendingQueueItems: Int = 0  // Track pending queue items for UI
    var processingStatusWindow: NSWindow?  // Processing status window
    var processingProgressBar: NSProgressIndicator?  // Progress bar reference
    var processingProgressLabel: NSTextField?  // Progress label reference
    var processingItemLabel: NSTextField?  // Current item label reference

    // State tracking
    var lastChangeCount: Int = 0
    var lastContentHash: String = ""
    var lastCopyTime: Date = Date.distantPast

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Create directories
        try? FileManager.default.createDirectory(at: AppConfig.doubleCopyDir, withIntermediateDirectories: true)

        // Install capture script
        installCaptureScript()

        // Hide dock icon (menu bar app only)
        NSApp.setActivationPolicy(.accessory)

        // Request notification permissions (UserNotifications framework for macOS 10.14+)
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            if let error = error {
                self.log("Notification permission error: \(error.localizedDescription)")
            } else {
                self.log("Notification permission granted: \(granted)")
            }
        }

        // Register for notifications
        NotificationCenter.default.addObserver(self, selector: #selector(showPreferences), name: NSNotification.Name("OpenPreferences"), object: nil)

        // Create status bar item FIRST (before modal which blocks)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem?.button {
            button.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "DoubleCopy")
            button.image?.isTemplate = true
        }

        // Create menu
        setupMenu()

        // Check prerequisites on first launch or if previously skipped
        let status = PrerequisiteChecker.shared.checkAll()
        if !status.allPassed && !UserSettings.shared.setupSkipped {
            showPrerequisitesModal()
        }

        // Initialize clipboard state
        lastChangeCount = NSPasteboard.general.changeCount

        // Start watching
        startWatcher()

        // Start queue monitor
        startQueueMonitor()

        // Start GitHub PR polling for mobile captures
        startPRPolling()

        // Show notification
        showNotification(title: "DoubleCopy Active", body: "Copy same content twice to capture to Obsidian", type: .info)

        log("DoubleCopy started")
    }

    func startQueueMonitor() {
        queueMonitor = QueueMonitor()
        queueMonitor?.delegate = self
        queueMonitor?.start()
        log("Queue monitor initialized")
    }

    func stopQueueMonitor() {
        queueMonitor?.stop()
        queueMonitor = nil
    }

    // MARK: - Marker File Monitoring for Mobile PRs (File System Events)

    var markerFileMonitor: DispatchSourceFileSystemObject?
    var markerFileDescriptor: Int32 = -1

    func startPRPolling() {
        stopPRPolling()
        startMarkerFileMonitor()
    }

    func stopPRPolling() {
        stopMarkerFileMonitor()
    }

    /// Start monitoring vault directory for .doublecopy-pending marker file
    /// Triggered when user does manual git pull
    func startMarkerFileMonitor() {
        let vaultPath = UserSettings.shared.obsidianVaultPath
        guard !vaultPath.isEmpty else {
            log("Marker file monitor: No vault path configured")
            return
        }

        let expandedPath = NSString(string: vaultPath).expandingTildeInPath

        // Monitor the vault directory for changes (marker file appears after git pull)
        markerFileDescriptor = open(expandedPath, O_EVTONLY)
        guard markerFileDescriptor >= 0 else {
            log("Marker file monitor: Could not open vault directory")
            return
        }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: markerFileDescriptor,
            eventMask: [.write, .extend, .rename],
            queue: DispatchQueue.global(qos: .utility)
        )

        source.setEventHandler { [weak self] in
            self?.checkForMarkerFile()
        }

        source.setCancelHandler { [weak self] in
            if let fd = self?.markerFileDescriptor, fd >= 0 {
                close(fd)
                self?.markerFileDescriptor = -1
            }
        }

        markerFileMonitor = source
        source.resume()

        log("Marker file monitor started (watching for .doublecopy-pending after git pull)")

        // Check once on startup in case marker already exists
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            self?.checkForMarkerFile()
        }
    }

    func stopMarkerFileMonitor() {
        markerFileMonitor?.cancel()
        markerFileMonitor = nil
    }

    /// Check if marker file exists and process PRs if found
    func checkForMarkerFile() {
        // Don't check if already processing or paused
        guard !isProcessingQueue && isRunning else { return }

        let vaultPath = UserSettings.shared.obsidianVaultPath
        guard !vaultPath.isEmpty else { return }

        let expandedPath = NSString(string: vaultPath).expandingTildeInPath
        let markerPath = "\(expandedPath)/.doublecopy-pending"

        if FileManager.default.fileExists(atPath: markerPath) {
            DispatchQueue.main.async { [weak self] in
                self?.log("Marker file detected - processing mobile PRs")
                self?.processPRsWithMarkerCleanup()
            }
        }
    }

    /// Process PRs and clean up marker file afterwards
    func processPRsWithMarkerCleanup() {
        let scriptPath = AppConfig.doubleCopyDir.appendingPathComponent("process-prs.sh")

        guard FileManager.default.fileExists(atPath: scriptPath.path) else {
            log("process-prs.sh not found at: \(scriptPath.path)")
            showNotification(title: "DoubleCopy", body: "PR script not found", type: .error)
            return
        }

        let vaultPath = UserSettings.shared.obsidianVaultPath
        let expandedPath = NSString(string: vaultPath).expandingTildeInPath

        showNotification(title: "DoubleCopy", body: "Processing mobile PRs...", type: .info)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = [scriptPath.path]
            process.currentDirectoryURL = URL(fileURLWithPath: expandedPath)

            let outputPipe = Pipe()
            process.standardOutput = outputPipe
            process.standardError = outputPipe

            do {
                try process.run()
                process.waitUntilExit()

                let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
                let output = String(data: outputData, encoding: .utf8) ?? ""

                DispatchQueue.main.async {
                    if process.terminationStatus == 0 {
                        self?.log("PR processing completed successfully")
                        self?.showNotification(title: "DoubleCopy", body: "Mobile PRs processed!", type: .success)

                        // Delete marker file after successful processing
                        self?.deleteMarkerFile()
                    } else {
                        self?.log("PR processing failed: \(output)")
                        self?.showNotification(title: "DoubleCopy", body: "PR processing failed", type: .error)
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self?.log("Error running process-prs.sh: \(error.localizedDescription)")
                    self?.showNotification(title: "DoubleCopy", body: "PR script error", type: .error)
                }
            }
        }
    }

    /// Delete the marker file and push the deletion to GitHub
    func deleteMarkerFile() {
        let vaultPath = UserSettings.shared.obsidianVaultPath
        guard !vaultPath.isEmpty else { return }

        let expandedPath = NSString(string: vaultPath).expandingTildeInPath
        let markerPath = "\(expandedPath)/.doublecopy-pending"

        DispatchQueue.global(qos: .utility).async { [weak self] in
            // Delete the local marker file
            do {
                try FileManager.default.removeItem(atPath: markerPath)
                self?.log("Deleted marker file locally")
            } catch {
                // File might already be gone
            }

            // Commit and push the deletion
            let commands = [
                ["git", "add", ".doublecopy-pending"],
                ["git", "commit", "-m", "DoubleCopy: Cleared pending marker"],
                ["git", "push"]
            ]

            for args in commands {
                let task = Process()
                task.executableURL = URL(fileURLWithPath: "/usr/bin/env")
                task.arguments = args
                task.currentDirectoryURL = URL(fileURLWithPath: expandedPath)
                task.standardOutput = FileHandle.nullDevice
                task.standardError = FileHandle.nullDevice

                do {
                    try task.run()
                    task.waitUntilExit()
                } catch {
                    // Continue even if git operations fail
                }
            }

            DispatchQueue.main.async {
                self?.log("Marker file cleanup completed")
            }
        }
    }

    /// Legacy method for API-based PR checking (fallback)
    func checkAndProcessPRs() {
        // Don't check if already processing or paused
        guard !isProcessingQueue && isRunning else { return }

        let repo = "ZorroCheng-MC/mymatrix"  // Default repo

        // Quick check if there are any PRs with doublecopy-inbox label
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        task.arguments = ["gh", "pr", "list", "--repo", repo,
                          "--label", "doublecopy-inbox", "--state", "open", "--json", "number", "--jq", "length"]

        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice

        do {
            try task.run()
            task.waitUntilExit()

            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            if let output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
               let count = Int(output), count > 0 {
                log("Found \(count) mobile PR(s) to process")
                processPRsNow()
            }
        } catch {
            // Silent fail - will retry on next poll
        }
    }

    func setupMenu() {
        let menu = NSMenu()

        let statusMenuItem = NSMenuItem(title: "DoubleCopy: Active", action: nil, keyEquivalent: "")
        statusMenuItem.tag = 100
        menu.addItem(statusMenuItem)

        let agentItem = NSMenuItem(title: "Agent: \(UserSettings.shared.selectedAgent.rawValue)", action: nil, keyEquivalent: "")
        agentItem.tag = 101
        menu.addItem(agentItem)

        // Queue status
        let queueItem = NSMenuItem(title: "Queue: 0 items", action: nil, keyEquivalent: "")
        queueItem.tag = 103
        menu.addItem(queueItem)

        menu.addItem(NSMenuItem.separator())

        let toggleItem = NSMenuItem(title: "Pause", action: #selector(toggleWatcher), keyEquivalent: "p")
        toggleItem.tag = 102
        menu.addItem(toggleItem)

        // Queue actions
        let processQueueItem = NSMenuItem(title: "Process Queue Now", action: #selector(processQueueNow), keyEquivalent: "q")
        processQueueItem.keyEquivalentModifierMask = [.command, .shift]
        processQueueItem.tag = 104
        menu.addItem(processQueueItem)

        let checkQueueItem = NSMenuItem(title: "Check Queue", action: #selector(checkQueueNow), keyEquivalent: "")
        checkQueueItem.tag = 105
        menu.addItem(checkQueueItem)

        // PR processing (mobile captures)
        let processPRsItem = NSMenuItem(title: "Process Mobile PRs", action: #selector(processPRsNow), keyEquivalent: "p")
        processPRsItem.keyEquivalentModifierMask = [.command, .shift]
        processPRsItem.tag = 106
        menu.addItem(processPRsItem)

        menu.addItem(NSMenuItem.separator())

        menu.addItem(NSMenuItem(title: "Check Prerequisites...", action: #selector(showPrerequisites), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Preferences...", action: #selector(showPreferences), keyEquivalent: ","))

        menu.addItem(NSMenuItem.separator())

        menu.addItem(NSMenuItem(title: "View Logs", action: #selector(viewLogs), keyEquivalent: "l"))
        menu.addItem(NSMenuItem(title: "View Queue Log", action: #selector(viewQueueLogs), keyEquivalent: ""))

        menu.addItem(NSMenuItem.separator())

        menu.addItem(NSMenuItem(title: "About DoubleCopy", action: #selector(showAbout), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q"))

        statusItem?.menu = menu
    }

    func installCaptureScript() {
        let vaultPath = UserSettings.shared.obsidianVaultPath
        let expandedVaultPath = NSString(string: vaultPath).expandingTildeInPath

        // v2.0: Uses standalone kf CLI instead of claude -p
        let scriptContent = """
        #!/bin/bash
        # DoubleCopy Capture Script (v2.0 — kf-cli)
        # Uses standalone kf CLI for knowledge capture

        CONTENT="$1"
        WORK_DIR="\(expandedVaultPath)"
        LOG_FILE="$HOME/.doublecopy/watcher.log"

        # Resolve kf binary
        KF_BIN=$(command -v kf 2>/dev/null || echo "")
        if [ -z "$KF_BIN" ]; then
            # Check common npm global paths
            for p in "$HOME/.local/bin/kf" "/usr/local/bin/kf" "/opt/homebrew/bin/kf" "$HOME/.npm-global/bin/kf"; do
                [ -x "$p" ] && KF_BIN="$p" && break
            done
        fi

        mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null || true

        log() {
            echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "$LOG_FILE" 2>/dev/null || true
        }

        if [ -z "$CONTENT" ]; then
            log "ERROR: No content provided"
            exit 1
        fi

        log "=== Capture started ==="
        log "Content length: ${#CONTENT} chars"
        log "Content preview: ${CONTENT:0:100}"

        if [ -z "$KF_BIN" ]; then
            log "ERROR: kf CLI not found. Install with: npm install -g kf-cli"
            osascript -e 'display notification "kf CLI not found. Install with: npm install -g kf-cli" with title "DoubleCopy Error"'
            exit 1
        fi

        export KF_VAULT_PATH="$WORK_DIR"
        cd "$WORK_DIR" || exit 1

        log "Running kf capture..."

        OUTPUT=$("$KF_BIN" capture "$CONTENT" 2>&1)
        EXIT_CODE=$?
        log "Exit code: $EXIT_CODE"
        log "kf output: ${OUTPUT:0:500}"

        if [ $EXIT_CODE -eq 0 ]; then
            # kf outputs "Saved: <filepath>" on success
            SAVED_PATH=$(echo "$OUTPUT" | grep -oE 'Saved: .+' | sed 's/Saved: //')

            if [ -n "$SAVED_PATH" ] && [ -f "$SAVED_PATH" ]; then
                CREATED_FILE=$(basename "$SAVED_PATH")
                echo "SUCCESS|$CREATED_FILE"
                log "✅ File created: $CREATED_FILE"
            else
                # Fallback: search for recently created file
                ACTUAL_FILE=$(find "$WORK_DIR" -maxdepth 1 -name "*.md" -type f -mmin -2 2>/dev/null | head -1)

                if [ -n "$ACTUAL_FILE" ]; then
                    ACTUAL_NAME=$(basename "$ACTUAL_FILE")
                    echo "SUCCESS|$ACTUAL_NAME"
                    log "✅ Found created file: $ACTUAL_NAME"
                else
                    echo "SUCCESS|unknown.md"
                    log "Note may have been created (path not found in output)"
                fi
            fi
            log "Capture completed"
        else
            echo "ERROR|Exit code $EXIT_CODE"
            log "Capture failed with exit code: $EXIT_CODE"
            log "Error output: ${OUTPUT:0:500}"
        fi

        exit $EXIT_CODE
        """

        try? scriptContent.write(to: AppConfig.captureScript, atomically: true, encoding: .utf8)

        // Make executable
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/chmod")
        process.arguments = ["+x", AppConfig.captureScript.path]
        try? process.run()
        process.waitUntilExit()

        // Install process-prs.sh for mobile PR processing
        installPRProcessorScript()

        // Install process-queue.sh for YouTube queue processing
        installQueueProcessorScript()
    }

    func installPRProcessorScript() {
        let vaultPath = UserSettings.shared.obsidianVaultPath
        let expandedVaultPath = NSString(string: vaultPath).expandingTildeInPath
        let repo = "ZorroCheng-MC/mymatrix"  // Default repo

        let prScriptContent = """
        #!/bin/bash
        # DoubleCopy PR Processor
        # Reads PRs directly from GitHub API and processes them
        # No workflow dependency - direct PR → Note conversion
        # Parallel: up to MAX_PARALLEL captures run concurrently

        # No set -e: background subshells handle their own errors

        VAULT_DIR="\(expandedVaultPath)"
        REPO="\(repo)"
        INBOX_LABEL="doublecopy-inbox"
        PROCESSED_LABEL="doublecopy-processed"
        LOG_FILE="$HOME/.doublecopy/pr-processor.log"

        # Resolve kf binary
        KF_BIN=$(command -v kf 2>/dev/null || echo "")
        if [ -z "$KF_BIN" ]; then
            for p in "$HOME/.local/bin/kf" "/usr/local/bin/kf" "/opt/homebrew/bin/kf" "$HOME/.npm-global/bin/kf"; do
                [ -x "$p" ] && KF_BIN="$p" && break
            done
        fi

        mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null || true

        log() {
            echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$LOG_FILE"
        }

        # Check prerequisites
        if ! command -v gh &> /dev/null; then
            log "ERROR: GitHub CLI (gh) not found. Install with: brew install gh"
            exit 1
        fi

        if ! gh auth status &> /dev/null; then
            log "ERROR: GitHub CLI not authenticated. Run: gh auth login"
            exit 1
        fi

        if [ -z "$KF_BIN" ]; then
            log "ERROR: kf CLI not found. Install with: npm install -g kf-cli"
            exit 1
        fi

        cd "$VAULT_DIR" || exit 1

        log "=== DoubleCopy PR Processor ==="
        log "Repository: $REPO"
        log "Looking for PRs with label: $INBOX_LABEL"

        # List open PRs with inbox label
        PRS=$(gh pr list --repo "$REPO" --label "$INBOX_LABEL" --state open --json number,title,body --jq '.[] | @base64')

        if [ -z "$PRS" ]; then
            log "No PRs found with label '$INBOX_LABEL'"
            exit 0
        fi

        COUNT=$(echo "$PRS" | wc -l | tr -d ' ')
        log "Found $COUNT PR(s) to process"

        MAX_PARALLEL=3
        PIDS=()
        RESULTS_DIR=$(mktemp -d)
        trap 'rm -rf "$RESULTS_DIR"' EXIT

        process_single_pr() {
            local PR_NUMBER="$1"
            local CONTENT="$2"
            local RESULT_FILE="$RESULTS_DIR/$PR_NUMBER"

            log "=== Starting PR #$PR_NUMBER ==="

            export KF_VAULT_PATH="$VAULT_DIR"
            OUTPUT=$("$KF_BIN" capture "$CONTENT" 2>&1)
            EXIT_CODE=$?

            if [ $EXIT_CODE -eq 0 ]; then
                log "✅ PR #$PR_NUMBER: capture succeeded"
                gh pr close "$PR_NUMBER" --repo "$REPO" --comment "Processed by DoubleCopy desktop app" 2>/dev/null || true
                gh pr edit "$PR_NUMBER" --repo "$REPO" --remove-label "$INBOX_LABEL" --add-label "$PROCESSED_LABEL" 2>/dev/null || true
                echo "SUCCESS" > "$RESULT_FILE"
            else
                log "❌ PR #$PR_NUMBER: capture failed (exit $EXIT_CODE)"
                log "Error: ${OUTPUT:0:300}"
                echo "FAILED" > "$RESULT_FILE"
            fi
        }

        for PR_B64 in $PRS; do
            PR_JSON=$(echo "$PR_B64" | base64 -d)

            PR_NUMBER=$(echo "$PR_JSON" | jq -r '.number')
            PR_TITLE=$(echo "$PR_JSON" | jq -r '.title')
            PR_BODY=$(echo "$PR_JSON" | jq -r '.body // ""')

            log "Queuing PR #$PR_NUMBER: $PR_TITLE"

            if echo "$PR_BODY" | grep -q "^---"; then
                CONTENT=$(echo "$PR_BODY" | awk '/^---$/{n++; next} n>=2')
            else
                CONTENT="$PR_BODY"
            fi

            if [ -z "$CONTENT" ] || [ "$CONTENT" = "null" ]; then
                CONTENT="$PR_TITLE"
            fi

            CONTENT=$(echo "$CONTENT" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')

            while [ "${#PIDS[@]}" -ge "$MAX_PARALLEL" ]; do
                NEW_PIDS=()
                for pid in "${PIDS[@]}"; do
                    if kill -0 "$pid" 2>/dev/null; then
                        NEW_PIDS+=("$pid")
                    fi
                done
                PIDS=("${NEW_PIDS[@]}")
                [ "${#PIDS[@]}" -ge "$MAX_PARALLEL" ] && sleep 1
            done

            process_single_pr "$PR_NUMBER" "$CONTENT" &
            PIDS+=($!)
        done

        log "Waiting for all parallel captures to finish..."
        for pid in "${PIDS[@]}"; do
            wait "$pid" 2>/dev/null || true
        done

        PROCESSED=$(grep -rl "SUCCESS" "$RESULTS_DIR" 2>/dev/null | wc -l | tr -d ' ')
        FAILED=$(grep -rl "FAILED" "$RESULTS_DIR" 2>/dev/null | wc -l | tr -d ' ')

        log ""
        log "=== PR Processing Complete ==="
        log "Processed: $PROCESSED, Failed: $FAILED"

        # Commit and push if any notes were created
        if [ $PROCESSED -gt 0 ]; then
            log "Checking for new files to commit..."
            git add -A
            if ! git diff --staged --quiet; then
                git commit -m "📝 DoubleCopy: Processed $PROCESSED PR capture(s)

        Co-Authored-By: Claude Opus 4.5 <noreply@anthropic.com>"
                git push
                log "Pushed to GitHub"
            fi
        fi

        # macOS notification
        if [ $PROCESSED -gt 0 ]; then
            osascript -e "display notification \\"Processed $PROCESSED PR(s)\\" with title \\"DoubleCopy\\"" 2>/dev/null || true
        fi

        exit 0
        """

        let prScriptPath = AppConfig.doubleCopyDir.appendingPathComponent("process-prs.sh")
        try? prScriptContent.write(to: prScriptPath, atomically: true, encoding: .utf8)

        // Make executable
        let chmod = Process()
        chmod.executableURL = URL(fileURLWithPath: "/bin/chmod")
        chmod.arguments = ["+x", prScriptPath.path]
        try? chmod.run()
        chmod.waitUntilExit()
    }

    func installQueueProcessorScript() {
        let vaultPath = UserSettings.shared.obsidianVaultPath
        let expandedVaultPath = NSString(string: vaultPath).expandingTildeInPath
        let queueDirPath = UserSettings.shared.queueSettings.queueDirPath

        let queueScriptContent = """
        #!/bin/bash
        # DoubleCopy Queue Processor (v2.0 — kf-cli parallel)
        # Processes queue items in parallel using kf CLI directly

        VAULT_DIR="\(expandedVaultPath)"
        QUEUE_DIR="$VAULT_DIR/\(queueDirPath)"
        LOG_FILE="$HOME/.doublecopy/queue-processor.log"
        MAX_PARALLEL=3

        # Resolve kf binary
        KF_BIN=$(command -v kf 2>/dev/null || echo "")
        if [ -z "$KF_BIN" ]; then
            for p in "$HOME/.local/bin/kf" "/usr/local/bin/kf" "/opt/homebrew/bin/kf" "$HOME/.npm-global/bin/kf"; do
                [ -x "$p" ] && KF_BIN="$p" && break
            done
        fi

        mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null || true

        log() {
            echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$LOG_FILE"
        }

        if [ -z "$KF_BIN" ]; then
            log "ERROR: kf CLI not found. Install with: npm install -g kf-cli"
            exit 1
        fi

        export KF_VAULT_PATH="$VAULT_DIR"
        cd "$VAULT_DIR" || exit 1

        # Pull latest from GitHub
        log "Pulling latest from GitHub..."
        git pull --rebase || true

        # Check if queue directory exists
        if [ ! -d "$QUEUE_DIR" ]; then
            log "Queue directory not found: $QUEUE_DIR"
            exit 0
        fi

        # Find all queue files (excluding README)
        QUEUE_FILES=$(find "$QUEUE_DIR" -name "*.json" -type f 2>/dev/null | grep -v README || true)

        if [ -z "$QUEUE_FILES" ]; then
            log "No items in queue"
            exit 0
        fi

        COUNT=$(echo "$QUEUE_FILES" | wc -l | tr -d ' ')
        log "Found $COUNT items in queue"

        RESULTS_DIR=$(mktemp -d)
        trap 'rm -rf "$RESULTS_DIR"' EXIT
        PIDS=()

        process_queue_item() {
            local QUEUE_FILE="$1"
            local FILENAME=$(basename "$QUEUE_FILE")
            local RESULT_FILE="$RESULTS_DIR/$FILENAME"
            local TYPE=$(jq -r '.type // "unknown"' "$QUEUE_FILE")
            local URL=$(jq -r '.url // ""' "$QUEUE_FILE")
            local BODY=$(jq -r '.body // .url // .title' "$QUEUE_FILE")

            log "=== Processing: $FILENAME (type: $TYPE) ==="

            local CAPTURE_INPUT=""
            case "$TYPE" in
                youtube)
                    CAPTURE_INPUT="$URL"
                    ;;
                *)
                    CAPTURE_INPUT="$BODY"
                    ;;
            esac

            if OUTPUT=$("$KF_BIN" capture "$CAPTURE_INPUT" 2>&1); then
                rm -f "$QUEUE_FILE"
                log "✅ $FILENAME: capture succeeded"
                echo "SUCCESS" > "$RESULT_FILE"
            else
                log "❌ $FILENAME: capture failed"
                log "Error: ${OUTPUT:0:300}"
                echo "FAILED" > "$RESULT_FILE"
            fi
        }

        for QUEUE_FILE in $QUEUE_FILES; do
            # Throttle parallel jobs
            while [ "${#PIDS[@]}" -ge "$MAX_PARALLEL" ]; do
                NEW_PIDS=()
                for pid in "${PIDS[@]}"; do
                    if kill -0 "$pid" 2>/dev/null; then
                        NEW_PIDS+=("$pid")
                    fi
                done
                PIDS=("${NEW_PIDS[@]}")
                [ "${#PIDS[@]}" -ge "$MAX_PARALLEL" ] && sleep 1
            done

            process_queue_item "$QUEUE_FILE" &
            PIDS+=($!)
        done

        log "Waiting for all captures to finish..."
        for pid in "${PIDS[@]}"; do
            wait "$pid" 2>/dev/null || true
        done

        PROCESSED=$(grep -rl "SUCCESS" "$RESULTS_DIR" 2>/dev/null | wc -l | tr -d ' ')
        FAILED=$(grep -rl "FAILED" "$RESULTS_DIR" 2>/dev/null | wc -l | tr -d ' ')

        log "=== Queue Processing Complete ==="
        log "Processed: $PROCESSED, Failed: $FAILED"

        # Commit and push if any notes were created
        if [ $PROCESSED -gt 0 ]; then
            git add -A
            if ! git diff --staged --quiet; then
                git commit -m "📝 DoubleCopy: Processed $PROCESSED queue items

        Co-Authored-By: Paperclip <noreply@paperclip.ing>"
                git push
                log "Pushed to GitHub"
            fi
        fi

        # macOS notification
        if [ $PROCESSED -gt 0 ]; then
            osascript -e "display notification \\"Processed $PROCESSED/$COUNT items\\" with title \\"DoubleCopy Queue\\"" 2>/dev/null || true
        fi

        exit 0
        """

        let queueScriptPath = AppConfig.doubleCopyDir.appendingPathComponent("process-queue.sh")
        try? queueScriptContent.write(to: queueScriptPath, atomically: true, encoding: .utf8)

        // Make executable
        let chmod = Process()
        chmod.executableURL = URL(fileURLWithPath: "/bin/chmod")
        chmod.arguments = ["+x", queueScriptPath.path]
        try? chmod.run()
        chmod.waitUntilExit()
    }

    func startWatcher() {
        watcherTimer = Timer.scheduledTimer(withTimeInterval: AppConfig.pollInterval, repeats: true) { [weak self] _ in
            self?.checkClipboard()
        }
        RunLoop.current.add(watcherTimer!, forMode: .common)
        isRunning = true
        updateStatusMenu()
    }

    func stopWatcher() {
        watcherTimer?.invalidate()
        watcherTimer = nil
        isRunning = false
        updateStatusMenu()
    }

    func updateStatusMenu() {
        // Guard against being called before statusItem is initialized
        guard let statusItem = statusItem else { return }

        // Use cached prerequisite status - DO NOT call checkAll() here as it spawns
        // external processes and blocks the main thread causing hangs
        let cachedStatus = UserSettings.shared.cachedPrerequisites
        let setupIncomplete = !cachedStatus.allPassed && !UserSettings.shared.setupSkipped

        if let menu = statusItem.menu {
            if let menuItem = menu.item(withTag: 100) {
                if isProcessing {
                    menuItem.title = "DoubleCopy: 🔄 Processing..."
                } else if setupIncomplete {
                    menuItem.title = "DoubleCopy: ⚠️ Setup Incomplete"
                } else {
                    menuItem.title = isRunning ? "DoubleCopy: Active" : "DoubleCopy: Paused"
                }
            }
            if let agentItem = menu.item(withTag: 101) {
                agentItem.title = "Agent: \(UserSettings.shared.selectedAgent.rawValue)"
            }
            if let toggleItem = menu.item(withTag: 102) {
                toggleItem.title = isRunning ? "Pause" : "Resume"
                toggleItem.isEnabled = !isProcessing  // Disable toggle while processing
            }
        }

        if let button = statusItem.button {
            if isProcessing {
                button.image = NSImage(systemSymbolName: "arrow.trianglehead.2.clockwise.rotate.90", accessibilityDescription: "DoubleCopy - Processing")
            } else if setupIncomplete {
                button.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: "DoubleCopy - Setup Incomplete")
            } else {
                button.image = NSImage(systemSymbolName: isRunning ? "doc.on.clipboard" : "doc.on.clipboard.fill", accessibilityDescription: "DoubleCopy")
            }
            button.image?.isTemplate = true
        }
    }

    func checkClipboard() {
        let currentChangeCount = NSPasteboard.general.changeCount

        guard currentChangeCount != lastChangeCount else { return }

        let currentTime = Date()
        let pasteboard = NSPasteboard.general

        // Check if clipboard has text content
        if let content = pasteboard.string(forType: .string),
           content.count >= AppConfig.minContentLength {

            let currentHash = content.md5Hash

            if currentHash == lastContentHash && !lastContentHash.isEmpty {
                let timeDiff = currentTime.timeIntervalSince(lastCopyTime)

                if timeDiff <= AppConfig.doubleInterval {
                    // DOUBLE COPY DETECTED!
                    log("🎯 Double copy detected! (\(String(format: "%.1f", timeDiff))s apart)")

                    // Play immediate sound feedback (before async HUD)
                    NSSound(named: NSSound.Name("Pop"))?.play()

                    captureContent(content)

                    lastContentHash = ""
                    lastCopyTime = Date.distantPast
                } else {
                    log("⏱️ Same content but too slow (\(String(format: "%.1f", timeDiff))s > \(String(format: "%.1f", AppConfig.doubleInterval))s)")
                    lastCopyTime = currentTime
                }
            } else {
                lastContentHash = currentHash
                lastCopyTime = currentTime
                log("📋 New content copied (\(content.count) chars) - copy again within \(String(format: "%.1f", AppConfig.doubleInterval))s to capture")
            }
        } else if hasNonTextContent(pasteboard) {
            // Non-text content detected - check for double-copy
            let nonTextHash = "non-text-content"

            if lastContentHash == nonTextHash {
                let timeDiff = currentTime.timeIntervalSince(lastCopyTime)

                if timeDiff <= AppConfig.doubleInterval {
                    // Double-copy of non-text content
                    log("🖼️ Double copy of non-text content detected")
                    showNotification(title: "Image/File Capture", body: "Coming soon! Currently only text is supported.", type: .info)
                    lastContentHash = ""
                    lastCopyTime = Date.distantPast
                } else {
                    lastCopyTime = currentTime
                }
            } else {
                lastContentHash = nonTextHash
                lastCopyTime = currentTime
                log("🖼️ Non-text content copied (image/file)")
            }
        }

        lastChangeCount = currentChangeCount
    }

    func hasNonTextContent(_ pasteboard: NSPasteboard) -> Bool {
        let nonTextTypes: [NSPasteboard.PasteboardType] = [
            .png, .tiff, .pdf,
            NSPasteboard.PasteboardType("public.jpeg"),
            NSPasteboard.PasteboardType("public.heic"),
            NSPasteboard.PasteboardType("com.apple.webarchive"),
            .fileURL
        ]

        for type in nonTextTypes {
            if pasteboard.data(forType: type) != nil {
                return true
            }
        }
        return false
    }

    func captureContent(_ content: String) {
        // Check if vault path is configured
        let vaultPath = UserSettings.shared.obsidianVaultPath
        if vaultPath.isEmpty {
            showErrorAlert(
                title: "Vault Not Configured",
                message: "Please set your Obsidian vault path in Preferences.",
                actionTitle: "Open Preferences",
                action: { [weak self] in self?.showPreferences() }
            )
            return
        }

        // Verify vault path exists
        let expandedPath = NSString(string: vaultPath).expandingTildeInPath
        if !FileManager.default.fileExists(atPath: expandedPath) {
            showErrorAlert(
                title: "Vault Not Found",
                message: "The configured vault path doesn't exist:\n\(vaultPath)",
                actionTitle: "Open Preferences",
                action: { [weak self] in self?.showPreferences() }
            )
            return
        }

        // Set processing state and update UI
        isProcessing = true
        updateStatusMenu()
        showNotification(title: "Capturing...", body: "Processing with kf CLI... (this may take a moment)", type: .processing, duration: 60.0)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            // Regenerate capture script with current vault path (moved to background)
            self?.installCaptureScript()
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = [AppConfig.captureScript.path, content]
            process.currentDirectoryURL = URL(fileURLWithPath: expandedPath)

            // Set up environment with claude paths
            var env = ProcessInfo.processInfo.environment
            let homeDir = FileManager.default.homeDirectoryForCurrentUser.path
            env["PATH"] = "\(homeDir)/.local/bin:\(homeDir)/.claude/local:/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:\(env["PATH"] ?? "")"
            process.environment = env

            let outputPipe = Pipe()
            process.standardOutput = outputPipe
            process.standardError = outputPipe

            do {
                try process.run()
                process.waitUntilExit()

                let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
                let output = String(data: outputData, encoding: .utf8) ?? ""

                DispatchQueue.main.async {
                    if process.terminationStatus == 0 {
                        // Parse output format: SUCCESS|filename.md or ERROR|message
                        let lines = output.components(separatedBy: "\n")
                        var createdFile: String? = nil

                        for line in lines {
                            if line.hasPrefix("SUCCESS|") {
                                createdFile = String(line.dropFirst(8))
                                break
                            }
                        }

                        if let filename = createdFile, !filename.isEmpty {
                            self?.showNotification(title: "Captured!", body: "Note created: \(filename)", type: .success)
                            self?.log("✅ Capture successful: \(filename)")

                            // Open in Obsidian using vault name
                            let vaultName = URL(fileURLWithPath: expandedPath).lastPathComponent
                            if let encodedVault = vaultName.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
                               let encodedFile = filename.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
                               let url = URL(string: "obsidian://open?vault=\(encodedVault)&file=\(encodedFile)") {
                                NSWorkspace.shared.open(url)
                            }
                        } else {
                            self?.showNotification(title: "Captured!", body: "Saved to Obsidian", type: .success)
                            self?.log("✅ Capture successful")
                        }
                    } else {
                        self?.handleCaptureError(output: output)
                    }

                    // Reset processing state
                    self?.isProcessing = false
                    self?.updateStatusMenu()
                }
            } catch {
                DispatchQueue.main.async {
                    self?.showNotification(title: "Error", body: error.localizedDescription, type: .error)
                    self?.log("❌ Error: \(error.localizedDescription)")

                    // Reset processing state
                    self?.isProcessing = false
                    self?.updateStatusMenu()
                }
            }
        }
    }

    func handleCaptureError(output: String) {
        log("❌ Capture failed: \(output)")

        let outputLower = output.lowercased()

        // Check for specific error patterns
        if outputLower.contains("not logged in") || outputLower.contains("authentication") ||
           outputLower.contains("unauthorized") || outputLower.contains("login") ||
           outputLower.contains("api key") || outputLower.contains("invalid_api_key") {
            showErrorAlert(
                title: "Authentication Required",
                message: "Not logged in. Please run 'claude' in Terminal to authenticate with your Anthropic account.",
                actionTitle: "Open Terminal",
                action: { self.openTerminal() }
            )
        } else if outputLower.contains("command not found") || outputLower.contains("kf: not found") {
            showErrorAlert(
                title: "kf CLI Not Found",
                message: "The kf CLI is not installed or not in PATH. Install with: npm install -g kf-cli",
                actionTitle: "Install Guide",
                action: {
                    if let url = URL(string: "https://github.com/ZorroCheng-MC/thebox/tree/main/packages/kf-cli") {
                        NSWorkspace.shared.open(url)
                    }
                }
            )
        } else if outputLower.contains("kf") && (outputLower.contains("not found") || outputLower.contains("unknown")) {
            showErrorAlert(
                title: "kf CLI Not Available",
                message: "The kf CLI may not be installed. Install with: npm install -g kf-cli",
                actionTitle: "View Documentation",
                action: {
                    if let url = URL(string: "https://github.com/ZorroCheng-MC/thebox/tree/main/packages/kf-cli") {
                        NSWorkspace.shared.open(url)
                    }
                }
            )
        } else if outputLower.contains("econnrefused") || outputLower.contains("connection refused") ||
                  outputLower.contains("obsidian") && outputLower.contains("not running") {
            showErrorAlert(
                title: "Cannot Connect to Obsidian",
                message: "Ensure Obsidian is running with the Local REST API plugin enabled.",
                actionTitle: "Learn More",
                action: {
                    if let url = URL(string: "obsidian://show-plugin?id=obsidian-local-rest-api") {
                        NSWorkspace.shared.open(url)
                    }
                }
            )
        } else {
            // Generic error
            showErrorAlert(
                title: "Capture Failed",
                message: "An error occurred. Check the logs for details.",
                actionTitle: "View Logs",
                action: { [weak self] in self?.viewLogs() }
            )
        }
    }

    func showErrorAlert(title: String, message: String, actionTitle: String, action: @escaping () -> Void) {
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = title
            alert.informativeText = message
            alert.alertStyle = .warning
            alert.addButton(withTitle: actionTitle)
            alert.addButton(withTitle: "Dismiss")

            if alert.runModal() == .alertFirstButtonReturn {
                action()
            }
        }
    }

    func openTerminal() {
        let script = "tell application \"Terminal\" to activate"
        if let appleScript = NSAppleScript(source: script) {
            appleScript.executeAndReturnError(nil)
        }
    }

    func showNotification(title: String, body: String, type: NotificationHUD.HUDType = .info, duration: TimeInterval = 3.0) {
        // Use custom floating HUD (works on all macOS versions, no permissions needed)
        NotificationHUD.shared.show(title: title, message: body, type: type, duration: duration)

        // Also send to system notification center (for Notification Center history)
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = nil  // Sound handled by HUD

        let identifier = UUID().uuidString
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)

        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                self.log("Notification error: \(error.localizedDescription)")
            }
        }
    }

    func log(_ message: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let timestamp = formatter.string(from: Date())
        let logMessage = "[\(timestamp)] \(message)\n"

        if let data = logMessage.data(using: .utf8) {
            if FileManager.default.fileExists(atPath: AppConfig.logFile.path) {
                if let handle = try? FileHandle(forWritingTo: AppConfig.logFile) {
                    handle.seekToEndOfFile()
                    handle.write(data)
                    handle.closeFile()
                }
            } else {
                try? data.write(to: AppConfig.logFile)
            }
        }

        print(logMessage, terminator: "")
    }

    // MARK: - Menu Actions

    @objc func toggleWatcher() {
        if isRunning {
            stopWatcher()
            log("Watcher paused")
        } else {
            startWatcher()
            log("Watcher resumed")
        }
    }

    @objc func showPrerequisites() {
        if prerequisitesWindow == nil {
            prerequisitesWindow = PrerequisitesWindowController()
        }
        prerequisitesWindow?.showWindow(nil)
        prerequisitesWindow?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func showPrerequisitesModal() {
        if prerequisitesWindow == nil {
            prerequisitesWindow = PrerequisitesWindowController()
        }
        guard let window = prerequisitesWindow?.window else { return }

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)

        // Run modal - blocks until user clicks Continue or Skip
        let response = NSApp.runModal(for: window)

        // Update status after modal closes
        updateStatusMenu()

        // If user completed setup successfully, clear the skipped flag
        if response == .OK {
            log("Prerequisites check completed successfully")
        } else {
            log("Prerequisites check skipped by user")
        }
    }

    @objc func showPreferences() {
        if preferencesWindow == nil {
            preferencesWindow = PreferencesWindowController()
        }
        preferencesWindow?.showWindow(nil)
        preferencesWindow?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func viewLogs() {
        if FileManager.default.fileExists(atPath: AppConfig.logFile.path) {
            NSWorkspace.shared.open(AppConfig.logFile)
        } else {
            let alert = NSAlert()
            alert.messageText = "No Logs Yet"
            alert.informativeText = "Log file will be created when activity is recorded."
            alert.runModal()
        }
    }

    @objc func showAbout() {
        let alert = NSAlert()
        alert.messageText = "DoubleCopy"
        alert.informativeText = """
        Version \(AppConfig.version)

        AI-powered clipboard capture for Obsidian.
        A ZoCorp product.

        Copy the same content twice quickly to capture it to Obsidian via kf CLI.

        Prerequisites:
        • kf CLI (npm install -g kf-cli)
        • Node.js
        • Obsidian

        github.com/ZorroCheng-MC/doublecopy
        """
        alert.alertStyle = .informational
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    @objc func quitApp() {
        stopQueueMonitor()
        stopPRPolling()
        closeProcessingStatusWindow()
        log("DoubleCopy quitting")
        NSApplication.shared.terminate(nil)
    }

    // MARK: - Processing Status Window

    func showProcessingStatusWindow(totalItems: Int) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            // Close existing window if any
            self.processingStatusWindow?.close()

            // Create window
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 400, height: 150),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.title = "Queue Processing"
            window.isReleasedWhenClosed = false
            window.level = .floating

            // Create content view
            let contentView = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 150))

            // Title label
            let titleLabel = NSTextField(labelWithString: "Processing Queue...")
            titleLabel.frame = NSRect(x: 20, y: 110, width: 360, height: 24)
            titleLabel.font = NSFont.boldSystemFont(ofSize: 16)
            contentView.addSubview(titleLabel)

            // Progress label
            let progressLabel = NSTextField(labelWithString: "Preparing... 0/\(totalItems)")
            progressLabel.frame = NSRect(x: 20, y: 80, width: 360, height: 20)
            progressLabel.font = NSFont.systemFont(ofSize: 13)
            contentView.addSubview(progressLabel)
            self.processingProgressLabel = progressLabel

            // Current item label
            let itemLabel = NSTextField(labelWithString: "")
            itemLabel.frame = NSRect(x: 20, y: 55, width: 360, height: 20)
            itemLabel.font = NSFont.systemFont(ofSize: 12)
            itemLabel.textColor = .secondaryLabelColor
            contentView.addSubview(itemLabel)
            self.processingItemLabel = itemLabel

            // Progress bar
            let progressBar = NSProgressIndicator(frame: NSRect(x: 20, y: 20, width: 360, height: 20))
            progressBar.style = .bar
            progressBar.minValue = 0
            progressBar.maxValue = Double(totalItems)
            progressBar.doubleValue = 0
            contentView.addSubview(progressBar)
            self.processingProgressBar = progressBar

            window.contentView = contentView

            // Center on screen
            window.center()
            window.makeKeyAndOrderFront(nil)

            self.processingStatusWindow = window
        }
    }

    func updateProcessingStatusWindow(current: Int, total: Int, currentItem: String) {
        DispatchQueue.main.async { [weak self] in
            self?.processingProgressLabel?.stringValue = "Processing \(current)/\(total)"
            self?.processingItemLabel?.stringValue = currentItem
            self?.processingProgressBar?.doubleValue = Double(current)
        }
    }

    func closeProcessingStatusWindow() {
        DispatchQueue.main.async { [weak self] in
            self?.processingStatusWindow?.close()
            self?.processingStatusWindow = nil
            self?.processingProgressLabel = nil
            self?.processingItemLabel = nil
            self?.processingProgressBar = nil
        }
    }

    // MARK: - Queue Actions

    @objc func processQueueNow() {
        log("Manual queue processing triggered")
        queueMonitor?.processQueue()
    }

    @objc func processPRsNow() {
        log("Manual PR processing triggered")
        let scriptPath = AppConfig.doubleCopyDir.appendingPathComponent("process-prs.sh")

        guard FileManager.default.fileExists(atPath: scriptPath.path) else {
            log("process-prs.sh not found at: \(scriptPath.path)")
            showNotification(title: "DoubleCopy", body: "PR script not found", type: .error)
            return
        }

        showNotification(title: "DoubleCopy", body: "Processing mobile PRs...", type: .info)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = [scriptPath.path]
            process.currentDirectoryURL = URL(fileURLWithPath: NSString(string: UserSettings.shared.obsidianVaultPath).expandingTildeInPath as String)

            let outputPipe = Pipe()
            process.standardOutput = outputPipe
            process.standardError = outputPipe

            do {
                try process.run()
                process.waitUntilExit()

                let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
                let output = String(data: outputData, encoding: .utf8) ?? ""

                DispatchQueue.main.async {
                    if process.terminationStatus == 0 {
                        self?.log("PR processing completed successfully")
                        self?.showNotification(title: "DoubleCopy", body: "Mobile PRs processed!", type: .success)
                    } else {
                        self?.log("PR processing failed: \(output)")
                        self?.showNotification(title: "DoubleCopy", body: "PR processing failed", type: .error)
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self?.log("Error running process-prs.sh: \(error.localizedDescription)")
                    self?.showNotification(title: "DoubleCopy", body: "PR script error", type: .error)
                }
            }
        }
    }

    @objc func checkQueueNow() {
        log("Manual queue check triggered")
        queueMonitor?.checkQueueDirectory()
        updateQueueStatus()
    }

    @objc func viewQueueLogs() {
        let logPath = AppConfig.doubleCopyDir.appendingPathComponent("queue-monitor.log")
        if FileManager.default.fileExists(atPath: logPath.path) {
            NSWorkspace.shared.open(logPath)
        } else {
            let alert = NSAlert()
            alert.messageText = "No Queue Log"
            alert.informativeText = "Queue monitor log file doesn't exist yet. Logs will be created when queue monitoring starts."
            alert.alertStyle = .informational
            alert.runModal()
        }
    }

    func updateQueueStatus() {
        guard let menu = statusItem?.menu,
              let queueItem = menu.item(withTag: 103) else { return }

        if isProcessingQueue {
            queueItem.title = "Queue: ⏳ Processing..."
        } else if pendingQueueItems > 0 {
            queueItem.title = "Queue: \(pendingQueueItems) items pending"
        } else {
            queueItem.title = "Queue: Empty"
        }

        // Update process button state
        if let processItem = menu.item(withTag: 104) {
            processItem.isEnabled = pendingQueueItems > 0 && !isProcessingQueue
        }
    }

    // MARK: - QueueMonitorDelegate

    func queueMonitor(_ monitor: QueueMonitor, didDetectNewItems count: Int) {
        log("Queue detected \(count) new items")
        pendingQueueItems = count
        updateQueueStatus()

        // Show notification
        showNotification(
            title: "📥 Queue Updated",
            body: "\(count) item\(count == 1 ? "" : "s") waiting to be processed",
            type: .info
        )
    }

    func queueMonitor(_ monitor: QueueMonitor, didStartProcessing itemCount: Int) {
        log("Queue processing started: \(itemCount) items")
        isProcessingQueue = true
        updateQueueStatus()
        updateStatusMenu()

        // Update menu bar icon to show processing
        if let button = statusItem?.button {
            button.image = NSImage(systemSymbolName: "arrow.triangle.2.circlepath", accessibilityDescription: "Processing Queue")
            button.image?.isTemplate = true
        }

        showNotification(
            title: "⏳ Processing Queue",
            body: "Processing \(itemCount) queued item\(itemCount == 1 ? "" : "s")...",
            type: .info
        )

        // Show processing window
        showProcessingStatusWindow(totalItems: itemCount)
    }

    func queueMonitor(_ monitor: QueueMonitor, didUpdateProgress current: Int, total: Int, currentItem: String) {
        log("Queue progress: \(current)/\(total) - \(currentItem)")

        // Update menu status
        if let menu = statusItem?.menu, let queueItem = menu.item(withTag: 103) {
            queueItem.title = "Queue: ⏳ \(current)/\(total) processing..."
        }

        // Update processing window
        updateProcessingStatusWindow(current: current, total: total, currentItem: currentItem)
    }

    func queueMonitor(_ monitor: QueueMonitor, didFinishProcessing success: Bool, processed: Int, failed: Int) {
        // Close processing window
        closeProcessingStatusWindow()
        log("Queue processing finished: \(processed) processed, \(failed) failed")
        isProcessingQueue = false
        pendingQueueItems = 0
        updateQueueStatus()
        updateStatusMenu()

        // Restore menu bar icon
        if let button = statusItem?.button {
            button.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "DoubleCopy")
            button.image?.isTemplate = true
        }

        if success && processed > 0 {
            showNotification(
                title: "✅ Queue Processed",
                body: "Successfully processed \(processed) item\(processed == 1 ? "" : "s")",
                type: .success
            )
        } else if failed > 0 {
            showNotification(
                title: "⚠️ Queue Processing Issues",
                body: "Processed: \(processed), Failed: \(failed)",
                type: .error
            )
        }

        // Refresh queue count
        queueMonitor?.checkQueueDirectory()
    }

    func queueMonitorLog(_ monitor: QueueMonitor, message: String) {
        // Queue monitor logs go to separate file, but we can also log here
        log("[QueueMonitor] \(message)")
    }
}

// MARK: - String MD5 Extension

extension String {
    var md5Hash: String {
        let data = Data(self.utf8)
        var hash = [UInt8](repeating: 0, count: Int(CC_MD5_DIGEST_LENGTH))
        data.withUnsafeBytes {
            _ = CC_MD5($0.baseAddress, CC_LONG(data.count), &hash)
        }
        return hash.map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - Main

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
