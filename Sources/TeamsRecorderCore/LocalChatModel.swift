import Foundation

/// A chat model that the app downloads and runs itself with llama-server.
public struct LocalChatModel: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let description: String
    public let repository: String
    public let fileName: String
    public let sizeInGB: Double
    /// Below this amount of memory the model makes the Mac too slow next to Teams.
    public let minimumMemoryGB: Int

    public var downloadURL: URL {
        URL(string: "https://huggingface.co/\(repository)/resolve/main/\(fileName)")!
    }

    public static let all = [
        LocalChatModel(
            id: "gemma-4-12b", name: "Gemma 4 12B", description: String(localized: "Sterk in meerdere talen"),
            repository: "unsloth/gemma-4-12b-it-GGUF", fileName: "gemma-4-12b-it-Q4_K_M.gguf",
            sizeInGB: 7.1, minimumMemoryGB: 32
        ),
        LocalChatModel(
            id: "qwen3.5-9b", name: "Qwen3.5 9B", description: String(localized: "Snel, goed in meerdere talen"),
            repository: "unsloth/Qwen3.5-9B-GGUF", fileName: "Qwen3.5-9B-Q4_K_M.gguf",
            sizeInGB: 5.7, minimumMemoryGB: 24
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
        supported(on: hardware).max { $0.minimumMemoryGB < $1.minimumMemoryGB }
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
