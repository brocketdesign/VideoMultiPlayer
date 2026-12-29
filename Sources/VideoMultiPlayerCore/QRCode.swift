import AppKit
import CoreImage

/// Renders text (the server's `http://<lan-ip>:<port>` address) as a QR code
/// image that phone cameras scan reliably.
public enum QRCode {

    /// The code is scaled with sharp module edges and baked onto a white
    /// background with a quiet-zone margin, so it stays scannable on its own —
    /// including on dark UI.
    public static func image(for text: String) -> NSImage? {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(text.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let matrix = filter.outputImage else { return nil }

        let scale = max(1.0, (280 / matrix.extent.width).rounded())
        let scaled = matrix.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let quietZone = (scaled.extent.width * 0.12).rounded()
        let extent = CGRect(x: 0, y: 0,
                            width: scaled.extent.width + quietZone * 2,
                            height: scaled.extent.height + quietZone * 2)
        let background = CIImage(color: CIColor.white).cropped(to: extent)
        let positioned = scaled.transformed(by: CGAffineTransform(translationX: quietZone, y: quietZone))
        let composed = positioned.composited(over: background)
        let rep = NSCIImageRep(ciImage: composed)
        let image = NSImage(size: rep.size)
        image.addRepresentation(rep)
        return image
    }
}
