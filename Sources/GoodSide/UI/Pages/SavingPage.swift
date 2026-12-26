// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import SwiftUI

/// Where the copies go, what they are called and what is in them.
struct SavingPage: View {
    @ObservedObject var settings: Settings
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.part) {
            Part(title: L("Where")) {
                Rows {
                    Segments(label: L("Where"), choices: [(.beside, L("Next to the original")), (.folder, L("Into one folder")), (.ask, L("Ask every time"))], selection: $settings.place).padding(.vertical, 12)
                    Divide()
                    SettingsRow(title: L("Folder"), note: settings.folder.map { Fmt.path($0.path) } ?? L("I will ask the first time"), sign: { SignTile { Image(systemName: "folder").font(.system(size: 14, weight: .medium)) } }) {
                        RowEnd(L("Choose…")) { if let folder = Saver.choose() { settings.folder = folder } }
                    }
                    .disabled(settings.place != .folder)
                    Divide()
                    ToggleRow(L("Show in Finder"), L("As soon as the copies are ready"), isOn: $settings.showsResult)
                }
                Text(verbatim: L("The originals are never touched: I always make a copy.")).font(.system(size: 11.5)).foregroundStyle(palette.secondary.color).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
            }
            Rows {
                SettingsRow(title: L("Add to the name"), note: "\u{200E}photo" + Saver.clean(settings.ending) + ".jpg") {
                    RowEnd { TextLine(label: L("Add to the name"), hint: Settings.usualEnding, text: $settings.ending, height: Metrics.field.height) }
                }
            }
            Part(title: L("Photos")) {
                Rows {
                    SettingsRow(title: L("Format")) {
                        RowEnd { PopUp(label: L("Format"), choices: [(.same, L("As the original")), (.jpeg, "JPEG"), (.png, "PNG"), (.heic, "HEIC")], selection: $settings.options.photoFormat) }
                    }
                    Divide()
                    SettingsRow(title: L("Quality of photos"), note: L("PNG never loses quality")) {
                        RowEnd {
                            HStack(spacing: 8) {
                                ThemeSlider(label: L("Quality of photos"), value: $settings.options.photoQuality, range: 40...100, step: 1)
                                Text(verbatim: Fmt.percent(Int(settings.options.photoQuality.rounded()))).font(.system(size: 12.5)).monospacedDigit().foregroundStyle(palette.secondary.color).frame(width: Metrics.sliderValue, alignment: .trailing)
                            }
                        }
                    }
                    .disabled(settings.options.photoFormat == .png)
                }
            }
            Part(title: L("Copies")) {
                Rows {
                    ToggleRow(L("Erase the metadata: place, date, camera"), L("The copy does not tell where, when and with what it was taken"), isOn: $settings.options.removesInfo)
                    Divide()
                    ToggleRow(L("Smaller files"), L("Videos and PDFs take half the room and are a little less sharp"), isOn: $settings.options.savesSpace)
                    Divide()
                    ToggleRow(L("Turn PDF pages into pictures"), L("Nobody will take the mark off or copy the text"), isOn: $settings.options.locksPages)
                }
            }
        }
    }
}
