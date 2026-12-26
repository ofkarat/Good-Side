// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import Foundation

/// The archive that every Word, Excel and PowerPoint file really is. What is not changed stays as it is, byte for byte.
struct Zip {
    enum Failure: Error { case notAnArchive, unknownKind }

    private struct Entry {
        let name: String
        var method: UInt16, sum: UInt32
        var packed: Data
        var size: Int
        /// The date, the time and the rights, as they were written.
        var time: UInt32 = 0x5D97_0000, made: UInt16 = 20, rights: UInt32 = 0
        var flags: UInt16 = 0
    }

    private var entries: [Entry] = []

    var names: [String] { entries.map(\.name) }

    init(_ data: Data) throws {
        let data = Data(data)
        func number(_ place: Int, _ count: Int) throws -> Int {
            guard place >= 0, place + count <= data.count else { throw Failure.notAnArchive }
            return (0..<count).reduce(0) { $0 | Int(data[place + $1]) << (8 * $1) }
        }
        // The list of everything stands at the end, and after it only a short note may follow.
        guard data.count > 21, let end = (max(0, data.count - 65_557)...data.count - 22).reversed().first(where: { (try? number($0, 4)) == 0x0605_4B50 }) else { throw Failure.notAnArchive }
        let count = try number(end + 10, 2)
        var place = try number(end + 16, 4)
        // 0xFFFF: an archive of more than four gigabytes. No document is that large.
        guard count < 0xFFFF, place < 0xFFFF_FFFF else { throw Failure.unknownKind }
        for _ in 0..<count {
            guard try number(place, 4) == 0x0201_4B50 else { throw Failure.notAnArchive }
            let flags = try number(place + 8, 2), method = try number(place + 10, 2), packed = try number(place + 20, 4), name = try number(place + 28, 2), local = try number(place + 42, 4)
            guard flags & 1 == 0, [0, 8].contains(method) else { throw Failure.unknownKind }
            guard place + 46 + name <= data.count, try number(local, 4) == 0x0403_4B50 else { throw Failure.notAnArchive }
            let start = local + 30 + (try number(local + 26, 2)) + (try number(local + 28, 2))
            guard start + packed <= data.count else { throw Failure.notAnArchive }
            entries.append(Entry(name: String(decoding: data[place + 46..<place + 46 + name], as: UTF8.self), method: UInt16(method), sum: UInt32(try number(place + 16, 4)),
                                 packed: data.subdata(in: start..<start + packed), size: try number(place + 24, 4), time: UInt32(try number(place + 12, 4)),
                                 made: UInt16(try number(place + 4, 2)), rights: UInt32(try number(place + 38, 4)), flags: UInt16(flags & 0x0800)))
            place += 46 + name + (try number(place + 30, 2)) + (try number(place + 32, 2))
        }
    }

    // MARK: Reading and changing

    /// Nil: there is no such file inside.
    func contents(_ name: String) throws -> Data? {
        guard let entry = entries.first(where: { $0.name == name }) else { return nil }
        if entry.method == 0 { return entry.packed }
        if entry.size == 0 { return Data() }
        let data = try (entry.packed as NSData).decompressed(using: .zlib) as Data
        guard data.count == entry.size, Self.sum(data) == entry.sum else { throw Failure.notAnArchive }
        return data
    }

    func text(_ name: String) throws -> String? {
        try contents(name).flatMap { String(data: $0, encoding: .utf8) ?? String(data: $0, encoding: .utf16) }
    }

    mutating func set(_ name: String, _ data: Data) {
        var entry = Entry(name: name, method: 0, sum: Self.sum(data), packed: data, size: data.count, flags: 0x0800)
        if let packed = try? (data as NSData).compressed(using: .zlib) as Data, packed.count < data.count {
            entry.method = 8
            entry.packed = packed
        }
        if let place = entries.firstIndex(where: { $0.name == name }) {
            (entry.time, entry.made, entry.rights) = (entries[place].time, entries[place].made, entries[place].rights)
            entries[place] = entry
        } else {
            entries.append(entry)
        }
    }

    mutating func set(_ name: String, _ text: String) { set(name, Data(text.utf8)) }

    // MARK: Writing

    var data: Data {
        var body = Data(), list = Data()
        func number<T: FixedWidthInteger>(_ value: T) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
        for entry in entries {
            let name = Data(entry.name.utf8), start = UInt32(body.count)
            let common = number(entry.flags) + number(entry.method) + number(entry.time) + number(entry.sum) + number(UInt32(entry.packed.count)) + number(UInt32(entry.size)) + number(UInt16(name.count)) + number(UInt16(0))
            body += number(UInt32(0x0403_4B50)) + number(UInt16(20)) + common + name + entry.packed
            list += number(UInt32(0x0201_4B50)) + number(entry.made) + number(UInt16(20)) + common
            list += number(UInt16(0)) + number(UInt16(0)) + number(UInt16(0)) + number(entry.rights) + number(start) + name
        }
        let count = number(UInt16(entries.count))
        return body + list + number(UInt32(0x0605_4B50)) + number(UInt32(0)) + count + count + number(UInt32(list.count)) + number(UInt32(body.count)) + number(UInt16(0))
    }

    private static let table: [UInt32] = (0..<256).map { start in
        (0..<8).reduce(UInt32(start)) { value, _ in value & 1 == 1 ? value >> 1 ^ 0xEDB8_8320 : value >> 1 }
    }

    /// The check sum of the format.
    static func sum(_ data: Data) -> UInt32 {
        ~data.reduce(~UInt32(0)) { table[Int(UInt8(truncatingIfNeeded: $0) ^ $1)] ^ $0 >> 8 }
    }
}
