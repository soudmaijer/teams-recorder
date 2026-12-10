import Foundation

/// The arguments for whisper-cli, measured against real Teams audio.
/// Without `-mc 0` whisper feeds its previous text back as context and gets stuck repeating it:
/// 30 minutes of a call gave 3459 near-duplicate segments and 65% invented words; with `-mc 0` and VAD, 1.
public enum WhisperArguments {
    /// Silero VAD for whisper.cpp: skips silence, where whisper invents text. 0.9 MB.
    public static let vadModelFileName = "ggml-silero-v5.1.2.bin"
    public static let vadModelURL = URL(string: "https://huggingface.co/ggml-org/whisper-vad/resolve/main/\(vadModelFileName)")!

    /// The whole file in one run, with whisper's own VAD. Only a fallback: `SpeechBlocks` gives the right times.
    /// `vadModel` nil runs without VAD, for example when its download failed.
    public static func transcribe(model: URL, wav: URL, language: String, outputBase: URL, vadModel: URL?) -> [String] {
        var arguments = ["-m", model.path, "-f", wav.path, "-l", language, "-oj", "-of", outputBase.path, "-np", "-pp", "-mc", "0"]
        if let vadModel { arguments += ["--vad", "-vm", vadModel.path] }
        return arguments
    }
}
