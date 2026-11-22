import AppKit

/// 外部画面のデスクトップ（操作スペース）の一覧と切り替え。
/// macOS に公開 API が無いので、Mission Control の情報は非公開の CGS 関数（yabai なども使うもの）で読む。
enum Spaces {
    struct Space: Equatable {
        let id: Int
        let isDesktop: Bool   // false はフルスクリーンのアプリ
        let number: Int?      // 「デスクトップ N へ切り替え」（⌃N）の N。全ディスプレイ通し
        let apps: [String]
    }

    /// ディスプレイのデスクトップを左から順に、表示中のものの id と一緒に返す。
    static func list(on display: CGDirectDisplayID) -> (spaces: [Space], current: Int)? {
        guard let mainConnection, let copyManagedDisplaySpaces,
              let monitors = copyManagedDisplaySpaces(mainConnection())?.takeRetainedValue() as? [[String: Any]] else { return nil }
        return parse(monitors, display: uuid(of: display), apps: apps(in:))
    }

    static func parse(_ monitors: [[String: Any]], display: String, apps: (Int) -> [String]) -> (spaces: [Space], current: Int)? {
        var number = 0
        for monitor in monitors {
            // 「ディスプレイごとに個別の操作スペース」がオフなら、全画面で1つ
            let isTarget = monitor["Display Identifier"] as? String == display || monitors.count == 1
            var spaces: [Space] = []
            for space in monitor["Spaces"] as? [[String: Any]] ?? [] {
                guard let id = space["ManagedSpaceID"] as? Int else { continue }
                let isDesktop = space["type"] as? Int == 0
                if isDesktop { number += 1 }
                if isTarget { spaces.append(Space(id: id, isDesktop: isDesktop, number: isDesktop ? number : nil, apps: apps(id))) }
            }
            if isTarget {
                return (spaces, (monitor["Current Space"] as? [String: Any])?["ManagedSpaceID"] as? Int ?? 0)
            }
        }
        return nil
    }

    /// そのデスクトップに置かれているウィンドウのアプリ名（手前から順、重複なし）。
    private static func apps(in space: Int) -> [String] {
        var names: [String] = []
        for window in windows(in: space) where !names.contains(window.app) { names.append(window.app) }
        return names
    }

    /// そのデスクトップにある普通のウィンドウ（手前から順。frame は CG 座標）。
    static func windows(in space: Int) -> [(id: CGWindowID, frame: CGRect, app: String)] {
        var setTags: Int64 = 0, clearTags: Int64 = 0
        guard let mainConnection, let copyWindowsWithOptionsAndTags,
              let windows = copyWindowsWithOptionsAndTags(mainConnection(), 0, [space] as CFArray, 2, &setTags, &clearTags)?
                .takeRetainedValue() as? [UInt32] else { return [] }
        var ids = windows.map { UnsafeRawPointer(bitPattern: UInt($0)) }
        guard let array = CFArrayCreate(nil, &ids, ids.count, nil),
              let infos = CGWindowListCreateDescriptionFromArray(array) as? [[String: Any]] else { return [] }
        return infos.compactMap { info in
            guard info[kCGWindowLayer as String] as? Int == 0, info[kCGWindowOwnerPID as String] as? pid_t != getpid(),
                  let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let dict = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: dict), frame.width >= 120, frame.height >= 80,
                  let app = info[kCGWindowOwnerName as String] as? String else { return nil }
            return (id, frame, app)
        }
    }

    /// そのデスクトップへ直接切り替える（途中のデスクトップを映さない）。
    /// ⌃数字の「デスクトップ N へ切り替え」を一時的に有効にして送る。効かなければ左右の切り替えを繰り返す。
    @MainActor static func show(_ target: Space, on display: CGDirectDisplayID) async {
        let uuid = uuid(of: display)
        if let number = target.number, number <= 16 {
            await pressDesktopKey(number) { await waitUntil(target.id, on: uuid) }
            if current(on: uuid) == target.id { return }
        }
        // フルスクリーンのアプリや、ショートカットが効かなかったとき（途中のデスクトップが一瞬見える）
        for _ in 0..<10 {
            guard let spaces = list(on: display)?.spaces,
                  let from = spaces.firstIndex(where: { $0.id == current(on: uuid) }),
                  let to = spaces.firstIndex(of: target), from != to else { return }
            await InputPoster.switchSpace(on: display, toRight: to > from)
            await waitUntil(spaces[from + (to > from ? 1 : -1)].id, on: uuid)
            if current(on: uuid) == spaces[from].id { return }   // ⌃←/→ が効かない（無効にされている）。カーソルを奪い続けない
        }
    }

    /// システム設定で無効になっていても、送る間だけ有効にして、終わったら元に戻す。
    @MainActor private static func pressDesktopKey(_ number: Int, whileEnabled wait: () async -> Void) async {
        let hotKey = Int32(117 + number)   // 118 = デスクトップ 1
        var character: UInt16 = 0, key: UInt16 = 0, modifiers: UInt32 = 0
        guard let getSymbolicHotKeyValue, let isSymbolicHotKeyEnabled, let setSymbolicHotKeyEnabled,
              getSymbolicHotKeyValue(hotKey, &character, &key, &modifiers) == 0 else { return }
        let wasEnabled = isSymbolicHotKeyEnabled(hotKey)
        if !wasEnabled { _ = setSymbolicHotKeyEnabled(hotKey, true) }
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: down) else { continue }
            event.flags = CGEventFlags(rawValue: UInt64(modifiers))
            event.setIntegerValueField(.eventSourceUserData, value: InputPoster.marker)
            event.post(tap: .cghidEventTap)
        }
        await wait()
        if !wasEnabled { _ = setSymbolicHotKeyEnabled(hotKey, false) }
    }

    @MainActor private static func waitUntil(_ space: Int, on uuid: String) async {
        for _ in 0..<20 where current(on: uuid) != space {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    private static func current(on uuid: String) -> Int {
        guard let mainConnection, let managedDisplayGetCurrentSpace else { return 0 }
        return managedDisplayGetCurrentSpace(mainConnection(), uuid as CFString)
    }

    private static func uuid(of display: CGDirectDisplayID) -> String {
        CGDisplayCreateUUIDFromDisplayID(display).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String } ?? ""
    }
}

// 非公開の CGS 関数（SkyLight）。将来の macOS で消えても起動できるよう、実行時に探す。
// 見つからなければ「画面一覧」は空振り（beep）になり、ほかの機能はそのまま動く
private func cgs<T>(_ name: String, _: T.Type) -> T? {
    dlsym(UnsafeMutableRawPointer(bitPattern: -2), name).map { unsafeBitCast($0, to: T.self) }   // -2 = RTLD_DEFAULT
}
private let mainConnection = cgs("CGSMainConnectionID", (@convention(c) () -> Int32).self)
private let copyManagedDisplaySpaces = cgs("CGSCopyManagedDisplaySpaces", (@convention(c) (Int32) -> Unmanaged<CFArray>?).self)
private let managedDisplayGetCurrentSpace = cgs("CGSManagedDisplayGetCurrentSpace", (@convention(c) (Int32, CFString) -> Int).self)
private let copyWindowsWithOptionsAndTags = cgs("CGSCopyWindowsWithOptionsAndTags",
    (@convention(c) (Int32, Int32, CFArray, Int32, UnsafeMutablePointer<Int64>, UnsafeMutablePointer<Int64>) -> Unmanaged<CFArray>?).self)
private let getSymbolicHotKeyValue = cgs("CGSGetSymbolicHotKeyValue",
    (@convention(c) (Int32, UnsafeMutablePointer<UInt16>, UnsafeMutablePointer<UInt16>, UnsafeMutablePointer<UInt32>) -> Int32).self)
private let isSymbolicHotKeyEnabled = cgs("CGSIsSymbolicHotKeyEnabled", (@convention(c) (Int32) -> Bool).self)
private let setSymbolicHotKeyEnabled = cgs("CGSSetSymbolicHotKeyEnabled", (@convention(c) (Int32, Bool) -> Int32).self)
