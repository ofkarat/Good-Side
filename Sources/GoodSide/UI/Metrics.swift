// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import SwiftUI

/// Every size of the windows, the sheets, the rows and the buttons. The views take them from here,
/// so that what is alike has the same size everywhere.
enum Metrics {
    // MARK: The window

    static let window = CGSize(width: 1180, height: 852), smallest = CGSize(width: 900, height: 600)
    /// The title of the page and the three buttons of the window.
    static let header: CGFloat = 52
    /// However wide the window is, a column of the settings is not wider than this.
    static let column: CGFloat = 760
    static let pageTop: CGFloat = 6, pageBottom: CGFloat = 24
    static let menuTop: CGFloat = 2, item: CGFloat = 34, itemGap: CGFloat = 3, divide: CGFloat = 8, foot: CGFloat = 14

    /// What depends on the size of the window.
    struct Room: Equatable {
        var menu: CGFloat = 192, margin: CGFloat = 24

        init(_ size: CGSize = window) { if size.width < 1000 { (menu, margin) = (168, 20) } }

        /// What the menu leaves for its words beside the signs.
        var word: CGFloat { menu - 62 }
        func column(in width: CGFloat) -> CGFloat { max(0, min(Metrics.column, width - 2 * margin)) }
    }

    // MARK: The work

    /// The tools at the side: the card they stand on, and the room around it.
    static let toolCard: CGFloat = 300, toolWidth = toolCard - 2 * cardMargin, toolGap: CGFloat = 10, toolEdge: CGFloat = 16
    static let tools = toolCard + toolEdge
    /// A switch with its word, two of them in a row.
    static let switchRow: CGFloat = 30
    /// What the search says and shows: two lines and a row of circles, whether there is anything or not.
    static let foundText: CGFloat = 32, found: CGFloat = 34, foundRow: CGFloat = 38
    /// A name with a slider or a list beside it, and its value.
    static let toolLine: CGFloat = 28, sliderName: CGFloat = 96, sliderValue: CGFloat = 40, sliderGap: CGFloat = 4
    static let slider: CGFloat = 24, sliderKnob: CGFloat = 18, sliderLine: CGFloat = 5
    /// A button with a sign or a picture over its word.
    static let toolTile: CGFloat = 52, tilePicture: CGFloat = 26, details: CGFloat = 24
    static let swatch: CGFloat = 20, logo = CGSize(width: 86, height: 70), places: CGFloat = 66
    /// A cover in the row of all covers of a file.
    static let chip = CGSize(width: 40, height: 28)
    /// Around the picture, the line under it, the row with the files.
    static let deskMargin: CGFloat = 14, deskCorner: CGFloat = 16, deskGap: CGFloat = 12, timeline: CGFloat = 36, file: CGFloat = 62, strip: CGFloat = 68, fileGap: CGFloat = 8
    static let badge: CGFloat = 18
    static let zoom: CGFloat = 28, zoomValue: CGFloat = 48
    /// A button of the bar.
    static let barButton: CGFloat = 150
    static let inviteSign: CGFloat = 84

    // MARK: Cards and rows

    static let part: CGFloat = 16, heading: CGFloat = 7
    static let cardCorner: CGFloat = 16, cardMargin: CGFloat = 13, rowMargin: CGFloat = 14
    static let row: CGFloat = 48, noteRow: CGFloat = 52, rowGap: CGFloat = 12
    /// A block of the panel in the list where their order is changed.
    static let block: CGFloat = 44
    /// A list, a text or a button at the end of a row.
    static let field = CGSize(width: 190, height: 30), fieldCorner: CGFloat = 8
    /// A button that is only a sign, and the room before it.
    static let sign: CGFloat = 28, signGap: CGFloat = 6
    static let toggle = CGSize(width: 38, height: 22)
    static let tile: CGFloat = 30
    /// The handle of a row that can be dragged.
    static let handle = CGSize(width: 22, height: 28)
    /// A check mark or a small sign before a text, the dot of something new, a line that shows how far something is.
    static let mark: CGFloat = 18, dot: CGFloat = 8, progress: CGFloat = 6
    /// As large as in the title bar.
    static let redButton: CGFloat = 14

    // MARK: Pictures

    /// The icon of Good Side: on its page, among the others, on a sheet, in the panel.
    static let aboutIcon: CGFloat = 76, choiceIcon: CGFloat = 54, sheetIcon: CGFloat = 40, panelIcon: CGFloat = 20
    /// The icon in the Dock. On a Retina display these are the 512 dots of its picture: a larger one costs memory and shows nothing more.
    static let dockIcon: CGFloat = 256
    static let theme: CGFloat = 64, code: CGFloat = 180

    // MARK: Pages with a text in the middle

    static let words: CGFloat = 440, bigSign: CGFloat = 72, emptySign: CGFloat = 60, link: CGFloat = 40

    // MARK: Buttons side by side

    static let gap: CGFloat = 8
    static let button: CGFloat = 30, segments: CGFloat = 38, segmentsMargin: CGFloat = 4
    /// What a button needs besides its words: for its edges, for a sign, and for air where the words set its width.
    static let buttonEdges: CGFloat = 12, buttonSign: CGFloat = 22, buttonAir: CGFloat = 16
    static let input: CGFloat = 34

    /// The bar at the lower edge of a page.
    static let bar: CGFloat = 40, barTop: CGFloat = 12, barBottom: CGFloat = 14
    /// A report beside the title.
    static let notice: CGFloat = 520, noticeTop: CGFloat = 7

    // MARK: Sheets

    static let message: CGFloat = 420, sheetMargin: CGFloat = 22
    static let sheetButton = CGSize(width: 130, height: 32)
    /// Long texts and lists, the license under its summary, what is new in a version that can be downloaded.
    static let texts: CGFloat = 330, license: CGFloat = 230, news: CGFloat = 200
    static let network: CGFloat = 46

    // MARK: The menu bar and the corner of the screen

    static let panel: CGFloat = 316, panelMargin: CGFloat = 12, panelCorner: CGFloat = 20, blockCorner: CGFloat = 14
    static let panelButton: CGFloat = 28, panelDrop: CGFloat = 96, panelSign: CGFloat = 26, panelCopy: CGFloat = 24, panelCopies = 3
    static let plate: CGFloat = 320, plateEdge: CGFloat = 20

    /// The picture on the page about the menu bar: its share of the column.
    static func picture(in column: CGFloat) -> CGFloat { min(max((column * 0.4).rounded(), 184), 280) }
}

private struct RoomKey: EnvironmentKey { static let defaultValue = Metrics.Room() }

extension EnvironmentValues {
    var room: Metrics.Room {
        get { self[RoomKey.self] }
        set { self[RoomKey.self] = newValue }
    }
}

/// How much room a text needs, so that buttons side by side get one width and one size of letters.
enum Fit {
    static func width(_ text: String, _ size: CGFloat = 13, _ weight: NSFont.Weight = .semibold) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight)]).width)
    }

    /// The narrowest width in which a text still has as many lines as in this one: so a text in the middle does not leave a lonely word in its last line.
    static func balanced(_ text: String, _ size: CGFloat, _ weight: NSFont.Weight = .regular, in room: CGFloat) -> CGFloat {
        let font = NSFont.systemFont(ofSize: size, weight: weight)
        func height(_ width: CGFloat) -> CGFloat { (text as NSString).boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font]).height }
        let whole = height(room) + 1
        var low = room / 2, high = room
        while high - low > 2 {
            let middle = (low + high) / 2
            if height(middle) > whole { low = middle } else { high = middle }
        }
        // The lines on the screen need a hair more.
        return min(room, ceil(high) + 4)
    }

    /// By how much the letters of all these texts have to be smaller for the longest of them to fit.
    static func scale(_ widths: [CGFloat], in room: CGFloat) -> CGFloat {
        guard let longest = widths.max(), longest > room, room > 0 else { return 1 }
        return max(0.6, room / longest)
    }
}
