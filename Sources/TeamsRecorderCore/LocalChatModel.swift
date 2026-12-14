import Foundation

/// A chat model that the app downloads and runs itself with llama-server.
public struct LocalChatModel: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let description: String
    public let repository: String
    /// Paths in the repository. A model in several files (a split GGUF) lists them all; llama-server opens the first.
    public let repositoryFiles: [String]
    public let sizeInGB: Double
    /// Below this amount of memory the model makes the Mac too slow next to Teams.
    public let minimumMemoryGB: Int
    /// Reads a long meeting in one request instead of in parts: its memory hardly grows with the context
    /// and it keeps details over a long text.
    public let readsLongMeetingsWhole: Bool
    /// Not measured on real meetings yet: offered, but never the recommended model.
    public let isExperimental: Bool

    public init(id: String, name: String, description: String, repository: String, repositoryFiles: [String],
                sizeInGB: Double, minimumMemoryGB: Int, readsLongMeetingsWhole: Bool = false, isExperimental: Bool = false) {
        self.isExperimental = isExperimental
        self.id = id
        self.name = name
        self.description = description
        self.repository = repository
        self.repositoryFiles = repositoryFiles
        self.sizeInGB = sizeInGB
        self.minimumMemoryGB = minimumMemoryGB
        self.readsLongMeetingsWhole = readsLongMeetingsWhole
    }

    /// Where each file goes, relative to the models folder: a single file at the top, several files in a folder
    /// of their own (llama-server finds the other parts next to the first).
    public var localPaths: [String] {
        let names = repositoryFiles.map { ($0 as NSString).lastPathComponent }
        return repositoryFiles.count == 1 ? names : names.map { "\(id)/\($0)" }
    }

    /// The file llama-server opens.
    public var localPath: String { localPaths[0] }

    public var downloadURLs: [URL] {
        repositoryFiles.map { URL(string: "https://huggingface.co/\(repository)/resolve/main/\($0)")! }
    }

    public static let all = [
        LocalChatModel(
            id: "gemma-4-12b", name: "Gemma 4 12B", description: String(localized: "Sterk in meerdere talen"),
            repository: "unsloth/gemma-4-12b-it-GGUF", repositoryFiles: ["gemma-4-12b-it-Q4_K_M.gguf"],
            sizeInGB: 7.1, minimumMemoryGB: 32
        ),
        LocalChatModel(
            id: "qwen3.5-9b", name: "Qwen3.5 9B", description: String(localized: "Snel, goed in meerdere talen"),
            repository: "unsloth/Qwen3.5-9B-GGUF", repositoryFiles: ["Qwen3.5-9B-Q4_K_M.gguf"],
            sizeInGB: 5.7, minimumMemoryGB: 24
        ),
        // MoE with about 3B active parameters: fast, and its linear attention keeps memory flat up to 128k context.
        // UD-IQ4_XS scored about the same as BF16 in Unsloth's check. The second file is its lookup table.
        LocalChatModel(
            id: "qwen4-35b-a3b", name: "Qwen4 35B-A3B", description: String(localized: "Experimenteel: leest een lange meeting in één keer"),
            repository: "unsloth/Qwen4-35B-A3B-GGUF",
            repositoryFiles: ["UD-IQ4_XS/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf", "UD-IQ4_XS/Qwen4-35B-A3B-UD-IQ4_XS-00002-of-00002.gguf"],
            sizeInGB: 32, minimumMemoryGB: 48, readsLongMeetingsWhole: true, isExperimental: true
        ),
        // Lucebox fine-tune of the same base that trims long thinking: their own check (130 problems, AMD GPU)
        // shows about the same accuracy at 2.6x the speed. UD-Q4_K_XL is the build they measured.
        LocalChatModel(
            id: "luceqwen4-35b-fast", name: "LuceQwen4 35B Fast", description: String(localized: "Experimenteel: Qwen4 35B-A3B met korter nadenken, sneller"),
            repository: "Lucebox/LuceQwen4-35B-Fast-GGUF",
            repositoryFiles: ["UD-Q4_K_XL/LuceQwen4-35B-Fast-UD-Q4_K_XL-00001-of-00002.gguf", "UD-Q4_K_XL/LuceQwen4-35B-Fast-UD-Q4_K_XL-00002-of-00002.gguf"],
            sizeInGB: 36, minimumMemoryGB: 48, readsLongMeetingsWhole: true, isExperimental: true
        ),
    ]

    public static func named(_ id: String) -> LocalChatModel? {
        all.first { $0.id == id }
    }
}

/// The Mac the app runs on, as far as running a local model is concerned.
public struct MacHardware: Equatable, Sendable {
    public let memoryGB: Int
    public let isAppleSilicon: Bool

    public init(memoryGB: Int, isAppleSilicon: Bool) {
        self.memoryGB = memoryGB
        self.isAppleSilicon = isAppleSilicon
    }

    public static var current: MacHardware {
        var isTranslated: Int32 = 0
        var size = MemoryLayout<Int32>.size
        sysctlbyname("sysctl.proc_translated", &isTranslated, &size, nil, 0)
        #if arch(arm64)
        let appleSilicon = true
        #else
        let appleSilicon = isTranslated == 1
        #endif
        return MacHardware(
            memoryGB: Int(ProcessInfo.processInfo.physicalMemory / 1_073_741_824),
            isAppleSilicon: appleSilicon
        )
    }
}

/// Decides which local chat models this Mac can run. Intel Macs and Macs with 16 GB or less run none:
/// a model of a useful size leaves too little memory for Teams and the rest.
public enum LocalChatModelAdvisor {
    public static func supported(on hardware: MacHardware) -> [LocalChatModel] {
        guard hardware.isAppleSilicon else { return [] }
        return LocalChatModel.all.filter { hardware.memoryGB >= $0.minimumMemoryGB }
    }

    /// The largest model that fits.
    public static func recommended(on hardware: MacHardware) -> LocalChatModel? {
        supported(on: hardware).filter { !$0.isExperimental }.max { $0.minimumMemoryGB < $1.minimumMemoryGB }
    }

    /// Why local models are not offered, or nil when they are.
    public static func reasonForNoLocalModels(on hardware: MacHardware) -> String? {
        if !hardware.isAppleSilicon { return String(localized: "Lokale modellen werken alleen goed op een Mac met Apple Silicon.") }
        if supported(on: hardware).isEmpty {
            return String(localized: "Deze Mac heeft \(hardware.memoryGB) GB geheugen. Voor een lokaal model is minstens 24 GB nodig: gebruik een remote model.")
        }
        return nil
    }
}
