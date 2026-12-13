import AppKit
import SwiftUI

@main struct RenderIcon {
    @MainActor static func main() throws {
        let shape = RoundedRectangle(cornerRadius: 185, style: .continuous)
        let art = Landscape().frame(width: 824, height: 824).clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.32), lineWidth: 5))
            .shadow(color: .black.opacity(0.24), radius: 16, y: 12)
            .frame(width: 1024, height: 1024)
        let renderer = ImageRenderer(content: art)
        func chunk(_ code: String, _ bytes: Data) -> Data {
            var length = UInt32(bytes.count + 8).bigEndian
            return Data(code.utf8) + Data(bytes: &length, count: 4) + bytes
        }
        var icons = Data()
        for (size, code) in [(16,"icp4"),(32,"icp5"),(64,"icp6"),(128,"ic07"),(256,"ic08"),
                             (512,"ic09"),(1024,"ic10"),(32,"ic11"),(64,"ic12"),(256,"ic13"),(512,"ic14")] {
            renderer.scale = CGFloat(size) / 1024
            let bitmap = NSBitmapImageRep(cgImage: renderer.cgImage!)
            icons.append(chunk(code, bitmap.representation(using: .png, properties: [:])!))
        }
        let file = URL(fileURLWithPath: CommandLine.arguments[1])
        try chunk("icns", icons).write(to: file)
        precondition(NSImage(contentsOf: file)?.representations.contains { $0.pixelsWide == 1024 } == true)
    }
}
