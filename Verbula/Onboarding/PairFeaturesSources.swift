import Capabilities
import Capture

extension PairFeatures.Sources {
    /// The system sources, with the OCR rule of ⌃⌥C (`TextRecognizer`, D6): O3 and A2 show the same
    /// state for the same feature.
    static let app = PairFeatures.Sources.system { pair in
        TextRecognizer().recognitionLanguages(for: pair)
    }
}
