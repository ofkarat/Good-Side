// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import SwiftUI

/// Which seconds become a GIF, how they go, and how large it gets.
struct GIFPanel: View {
    @ObservedObject var settings: Settings
    @ObservedObject var library: Library

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.toolGap) {
            Part(title: L("From where to where")) {
                Card {
                    PieceRows(library: library, deed: .gif)
                    ToolNote(note, lines: 3).frame(height: 46, alignment: .topLeading).padding(.top, 9)
                }
            }
            Part(title: L("How it goes")) {
                Card {
                    ChoiceTiles(choices: [(GIFPlan.Way.forward, L("Forward")), (.backward, L("Backward")), (.both, L("There and back"))], columns: 3, isChosen: { settings.gif.way == $0 }, choose: { settings.gif.way = $0 }) { TileSign(symbol: $0.symbol) }.padding(.bottom, 9)
                    SliderRows(sliders: [ToolSlider(title: L("Speed"), value: $settings.gif.speed, range: 25...300, step: 5)])
                }
            }
            Part(title: L("How large")) {
                Card {
                    caption(L("The longer side, in pixels"))
                    Segments(label: L("The longer side, in pixels"), choices: GIFPlan.sides.map { ($0, String($0)) }, selection: $settings.gif.side).padding(.bottom, 11)
                    caption(L("Pictures in a second"))
                    Segments(label: L("Pictures in a second"), choices: GIFPlan.rates.map { ($0, String($0)) }, selection: $settings.gif.rate).padding(.bottom, 11)
                    ToolLine(title: L("Not larger than"), titles: [L("Not larger than")]) {
                        PopUp(label: L("Not larger than"), choices: GIFPlan.limits.map { ($0, $0 == 0 ? L("No limit") : Fmt.size(Int64($0) * 1_000_000)) }, selection: $settings.gif.most).frame(height: Metrics.toolLine)
                    }
                    ToolNote(L("If the GIF gets larger, I make its pictures smaller until it fits.")).padding(.top, 6)
                }
            }
        }
    }

    private var note: String {
        guard let file = library.file else { return L("Move the handles under the video, or stop it where the GIF has to begin and press a button.") }
        return file.kind == .video ? L("Move the handles under the video, or stop it where the GIF has to begin and press a button.") : L("A GIF is made of a video. Other files stay what they are.")
    }

    private func caption(_ text: String) -> some View { ToolNote(text, lines: 1).padding(.bottom, 5) }
}

private extension GIFPlan.Way {
    var symbol: String {
        switch self {
        case .forward: return "arrow.right"
        case .backward: return "arrow.left"
        case .both: return "arrow.left.arrow.right"
        }
    }
}
