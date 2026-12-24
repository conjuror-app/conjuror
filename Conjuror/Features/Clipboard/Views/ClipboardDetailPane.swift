import AppKit
import ImageIO
import SwiftUI

struct ClipboardDetailPane: View {
  private static let previewableExtensions: Set<String> = [
    "png", "jpg", "jpeg", "gif", "webp", "bmp", "ico", "tif", "tiff", "heic", "pdf",
  ]

  let item: ClipboardItem
  let fullText: String
  let previewImageData: Data?
  let pastesIntoPreviousApp: Bool
  let actionTitle: String
  let onTogglePin: () -> Void
  let onCopyOCRText: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      previewContent
        .frame(maxWidth: .infinity, maxHeight: .infinity)

      metadataSection

      Divider()

      actionsBar
    }
    .padding(12)
    .background(.black.opacity(0.06))
  }

  @ViewBuilder
  private var previewContent: some View {
    switch item.content {
    case .image:
      if let previewImageData, let image = NSImage(data: previewImageData) {
        Image(nsImage: image)
          .resizable()
          .interpolation(.high)
          .scaledToFit()
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
      } else {
        previewPlaceholder("Preview unavailable")
      }

    case .files(let paths):
      if paths.count == 1, let path = paths.first {
        singleFilePreview(path: path)
      } else {
        ScrollView {
          VStack(alignment: .leading, spacing: 6) {
            ForEach(paths, id: \.self) { path in
              HStack(spacing: 8) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                  .resizable()
                  .interpolation(.high)
                  .scaledToFit()
                  .frame(width: 22, height: 22)

                VStack(alignment: .leading, spacing: 1) {
                  Text(URL(fileURLWithPath: path).lastPathComponent)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                  Text(path)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                }
              }
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(8)
        .background(
          .primary.opacity(0.05),
          in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
      }

    case .text:
      if let color = item.color {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
          .fill(
            Color(
              red: Double(color.red) / 255,
              green: Double(color.green) / 255,
              blue: Double(color.blue) / 255
            )
          )
          .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
              .strokeBorder(.primary.opacity(0.14), lineWidth: 0.5)
          }
      } else {
        ScrollView {
          Text(fullText)
            .font(.system(size: 11.5, design: .monospaced))
            .foregroundStyle(.primary.opacity(0.9))
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
        }
        .padding(10)
        .background(
          .primary.opacity(0.05),
          in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
        .overlay {
          RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(.primary.opacity(0.08), lineWidth: 0.5)
        }
      }
    }
  }

  @ViewBuilder
  private func singleFilePreview(path: String) -> some View {
    let url = URL(fileURLWithPath: path)
    let fileExtension = url.pathExtension.lowercased()
    if Self.previewableExtensions.contains(fileExtension),
      let rendered = Self.renderFilePreview(url: url, isPDF: fileExtension == "pdf")
    {
      Image(nsImage: rendered)
        .resizable()
        .interpolation(.high)
        .scaledToFit()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    } else {
      Image(nsImage: NSWorkspace.shared.icon(forFile: path))
        .resizable()
        .interpolation(.high)
        .scaledToFit()
        .frame(width: 72, height: 72)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  private func previewPlaceholder(_ message: String) -> some View {
    Text(message)
      .font(.callout)
      .foregroundStyle(.secondary)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
  }

  private var metadataSection: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 6) {
        if let bundlePath = item.source?.bundlePath {
          Image(nsImage: ApplicationIconCache.shared.icon(for: URL(fileURLWithPath: bundlePath)))
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: 14, height: 14)
        }

        if let sourceName = item.source?.name {
          Text("Copied from \(sourceName)")
            .lineLimit(1)
        } else {
          Text("Copied")
        }

        Text("·")
        Text(item.lastCopiedAt.formatted(.relative(presentation: .named, unitsStyle: .abbreviated)))
          .lineLimit(1)
      }
      .font(.system(size: 11))
      .foregroundStyle(.secondary)

      Text(detailSubtitle)
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(.primary.opacity(0.86))
        .lineLimit(1)
        .truncationMode(.middle)
    }
  }

  private var detailSubtitle: String {
    switch item.content {
    case .image(let name, let width, let height, let byteCount, _):
      let ext = URL(fileURLWithPath: name).pathExtension.uppercased()
      return "\(ext) · \(width) × \(height) · \(ClipboardItem.formattedByteCount(byteCount))"
    case .files(let paths):
      if paths.count == 1, let first = paths.first {
        return first
      }
      return "\(paths.count) files"
    case .text:
      if let color = item.color {
        return color.rgbDescription
      }
      let label = item.kind == .links ? "Link" : item.kind == .emails ? "Email" : "Text"
      let suffix = item.hasRichTextFormats ? " · Rich" : ""
      return "\(label) · \(fullText.count) chars\(suffix)"
    }
  }

  private var actionsBar: some View {
    HStack(spacing: 8) {
      Button(action: onTogglePin) {
        InlineSecondaryHint(keys: "⌘.", title: item.isPinned ? "Unpin" : "Pin")
      }
      .buttonStyle(.plain)

      if case .text = item.content, item.hasRichTextFormats {
        InlineSecondaryHint(keys: "⇧↵", title: "Plain")
      } else if case .image = item.content,
        !item.ocrText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      {
        Button(action: onCopyOCRText) {
          HStack(spacing: 4) {
            Image(systemName: "text.viewfinder")
              .font(.system(size: 10.5))
            Text("Copy Text")
              .font(.system(size: 11, weight: .medium))
          }
          .foregroundStyle(.primary.opacity(0.85))
          .padding(.horizontal, 7)
          .padding(.vertical, 3)
          .background(.primary.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)
      } else if pastesIntoPreviousApp {
        InlineSecondaryHint(keys: "⌘↵", title: "Copy")
      }

      Spacer(minLength: 4)
      InlineActionPill(title: actionTitle)
    }
  }

  private static func renderFilePreview(url: URL, isPDF: Bool) -> NSImage? {
    if isPDF {
      guard let document = CGPDFDocument(url as CFURL),
        let page = document.page(at: 1)
      else { return nil }
      let box = page.getBoxRect(.cropBox)
      let rotated = page.rotationAngle % 180 != 0
      let pageWidth = rotated ? box.height : box.width
      let pageHeight = rotated ? box.width : box.height
      guard pageWidth > 0, pageHeight > 0 else { return nil }

      let targetWidth = 480
      let targetHeight = max(
        1,
        min(Int(round(Double(targetWidth) * pageHeight / pageWidth)), 2_048)
      )
      let colorSpace = CGColorSpaceCreateDeviceRGB()
      guard
        let context = CGContext(
          data: nil,
          width: targetWidth,
          height: targetHeight,
          bitsPerComponent: 8,
          bytesPerRow: targetWidth * 4,
          space: colorSpace,
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
      else { return nil }

      context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
      context.fill(CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
      context.scaleBy(
        x: CGFloat(targetWidth) / pageWidth,
        y: CGFloat(targetHeight) / pageHeight
      )
      context.concatenate(
        page.getDrawingTransform(
          .cropBox,
          rect: CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight),
          rotate: 0,
          preserveAspectRatio: true
        )
      )
      context.drawPDFPage(page)

      guard let cgImage = context.makeImage() else { return nil }
      return NSImage(cgImage: cgImage, size: NSSize(width: targetWidth, height: targetHeight))
    }

    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: 640,
    ]
    guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    else { return nil }
    return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
  }
}
