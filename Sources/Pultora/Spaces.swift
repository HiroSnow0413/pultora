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
        let monitors = CGSCopyManagedDisplaySpaces(CGSMainConnectionID()) as? [[String: Any]] ?? []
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
        let windows = CGSCopyWindowsWithOptionsAndTags(CGSMainConnectionID(), 0, [space] as CFArray, 2, &setTags, &clearTags)
            as? [UInt32] ?? []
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
        }
    }

    /// システム設定で無効になっていても、送る間だけ有効にして、終わったら元に戻す。
    @MainActor private static func pressDesktopKey(_ number: Int, whileEnabled wait: () async -> Void) async {
        let hotKey = Int32(117 + number)   // 118 = デスクトップ 1
        var character: UInt16 = 0, key: UInt16 = 0, modifiers: UInt32 = 0
        guard CGSGetSymbolicHotKeyValue(hotKey, &character, &key, &modifiers) == .success else { return }
        let wasEnabled = CGSIsSymbolicHotKeyEnabled(hotKey)
        if !wasEnabled { _ = CGSSetSymbolicHotKeyEnabled(hotKey, true) }
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: down) else { continue }
            event.flags = CGEventFlags(rawValue: UInt64(modifiers))
            event.setIntegerValueField(.eventSourceUserData, value: InputPoster.marker)
            event.post(tap: .cghidEventTap)
        }
        await wait()
        if !wasEnabled { _ = CGSSetSymbolicHotKeyEnabled(hotKey, false) }
    }

    @MainActor private static func waitUntil(_ space: Int, on uuid: String) async {
        for _ in 0..<20 where current(on: uuid) != space {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    private static func current(on uuid: String) -> Int {
        CGSManagedDisplayGetCurrentSpace(CGSMainConnectionID(), uuid as CFString)
    }

    private static func uuid(of display: CGDirectDisplayID) -> String {
        CGDisplayCreateUUIDFromDisplayID(display).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String } ?? ""
    }
}

// 非公開の CGS 関数（SkyLight）
@_silgen_name("CGSMainConnectionID") private func CGSMainConnectionID() -> Int32
@_silgen_name("CGSCopyManagedDisplaySpaces") private func CGSCopyManagedDisplaySpaces(_ cid: Int32) -> CFArray
@_silgen_name("CGSManagedDisplayGetCurrentSpace") private func CGSManagedDisplayGetCurrentSpace(_ cid: Int32, _ display: CFString) -> Int
@_silgen_name("CGSCopyWindowsWithOptionsAndTags")
private func CGSCopyWindowsWithOptionsAndTags(_ cid: Int32, _ owner: Int32, _ spaces: CFArray, _ options: Int32,
                                              _ setTags: UnsafeMutablePointer<Int64>, _ clearTags: UnsafeMutablePointer<Int64>) -> CFArray
@_silgen_name("CGSGetSymbolicHotKeyValue")
private func CGSGetSymbolicHotKeyValue(_ hotKey: Int32, _ character: UnsafeMutablePointer<UInt16>,
                                       _ key: UnsafeMutablePointer<UInt16>, _ modifiers: UnsafeMutablePointer<UInt32>) -> CGError
@_silgen_name("CGSIsSymbolicHotKeyEnabled") private func CGSIsSymbolicHotKeyEnabled(_ hotKey: Int32) -> Bool
@_silgen_name("CGSSetSymbolicHotKeyEnabled") private func CGSSetSymbolicHotKeyEnabled(_ hotKey: Int32, _ enabled: Bool) -> CGError
