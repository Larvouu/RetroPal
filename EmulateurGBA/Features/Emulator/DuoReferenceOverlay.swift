//
//  DuoReferenceOverlay.swift
//  EmulateurGBA
//
//  DEBUG only (iPhone Duo review, 2026-12-02). On the screenshot page, on the
//  iPhone Duo, CLIP shows or hides a reference layout over the page: each
//  control and screen of an established touch layout for the same console and
//  the same Duo window, drawn as a red dashed rectangle with its name in red
//  at its centre, so our controls' places and sizes can be compared on a
//  device nobody has in hand.
//
//  The reference is NOT in the app: it is read at run time from
//  `duo-reference.json` in the app's Documents folder (Files ▸ On My iPhone ▸
//  Retro Pal), put there by hand for the review. Its format is ours:
//
//      { "<system>-<outer|inner>-<portrait|landscape>": [[label, x, y, w, h], ...] }
//
//  in the window's points, `system` being `PreviewSystem`'s raw value. A
//  window with no entry, or no file at all, shows a one-line note instead.
//  Nothing of this ships: the file is DEBUG, and so is the page.
//

#if DEBUG
import UIKit

final class DuoReferenceOverlayView: UIView {

    /// The file's name in Documents.
    static let fileName = "duo-reference.json"

    private struct Box {
        let label: String
        let frame: CGRect
    }

    private var boxes: [Box] = []
    private var note: String?
    private let noteLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        contentMode = .redraw
        noteLabel.textColor = .systemRed
        noteLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        noteLabel.numberOfLines = 0
        noteLabel.textAlignment = .center
        addSubview(noteLabel)
    }
    required init?(coder: NSCoder) { fatalError() }

    /// Loads the reference for `system` on this Duo window (`screen`, the
    /// window's shape) from the file, read again at every call so a new file
    /// shows without relaunching.
    func load(system: PreviewSystem, screen: DuoScreen, landscape: Bool) {
        let key = "\(system.rawValue)-\(screen == .outer ? "outer" : "inner")-\(landscape ? "landscape" : "portrait")"
        boxes = []
        note = nil
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first,
              let data = try? Data(contentsOf: docs.appendingPathComponent(Self.fileName)),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            note = "No \(Self.fileName) in Documents"
            setNeedsLayout(); setNeedsDisplay()
            return
        }
        guard let rows = root[key] as? [[Any]] else {
            note = "No reference for \(key)"
            setNeedsLayout(); setNeedsDisplay()
            return
        }
        for row in rows {
            guard row.count == 5, let label = row[0] as? String else { continue }
            let n = row.dropFirst().compactMap { ($0 as? NSNumber).map { CGFloat($0.doubleValue) } }
            guard n.count == 4 else { continue }
            boxes.append(Box(label: label, frame: CGRect(x: n[0], y: n[1], width: n[2], height: n[3])))
        }
        setNeedsLayout(); setNeedsDisplay()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        noteLabel.text = note
        noteLabel.isHidden = note == nil
        let size = noteLabel.sizeThatFits(CGSize(width: bounds.width - 32, height: .greatestFiniteMagnitude))
        noteLabel.frame = CGRect(x: (bounds.width - size.width) / 2, y: bounds.midY - size.height / 2,
                                 width: size.width, height: size.height)
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let red = UIColor.systemRed
        ctx.setStrokeColor(red.cgColor)
        ctx.setLineWidth(1.5)
        ctx.setLineDash(phase: 0, lengths: [5, 3])
        for box in boxes {
            ctx.stroke(box.frame)
        }
        ctx.setLineDash(phase: 0, lengths: [])
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 11, weight: .bold),
            .foregroundColor: red,
        ]
        for box in boxes {
            let text = NSAttributedString(string: box.label, attributes: attributes)
            let size = text.size()
            text.draw(at: CGPoint(x: box.frame.midX - size.width / 2, y: box.frame.midY - size.height / 2))
        }
    }
}
#endif
