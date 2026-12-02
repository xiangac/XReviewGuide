//
//  XReviewGuideStore.swift
//  XReviewGuide
//
//  【模块】XReviewGuide
//  【职责】设备态 / 账号态持久化抽象与 UserDefaults 默认实现
//

import Foundation

/// 评分引导持久化协议。
///
/// 设备块与账号块分离：年配额在设备、冷却 / 完成态在账号，便于日后换成 API 同步实现。
public protocol XReviewGuideStore: AnyObject {
    /// 读取设备级状态；无数据时实现方应返回空默认态。
    func loadDevice() -> XReviewDeviceState

    /// 覆盖写入设备级状态。
    ///
    /// - Parameter state: 最新设备态（含好评分流日期列表）。
    func saveDevice(_ state: XReviewDeviceState)

    /// 读取指定账号桶状态；无数据时返回空默认态。
    ///
    /// - Parameter id: 账号桶 id（如 `user_123` / `guest_xxx`）。
    func loadAccount(id: String) -> XReviewAccountState

    /// 覆盖写入指定账号桶。
    ///
    /// - Parameters:
    ///   - id: 账号桶 id。
    ///   - state: 最新账号态。
    func saveAccount(id: String, _ state: XReviewAccountState)
}

/// 基于 `UserDefaults` 的默认实现。
///
/// 键约定：
/// - 设备：`{prefix}device`
/// - 账号：`{prefix}account.{id}`
///
/// 编解码失败时读操作回落空默认、写操作静默跳过，避免污染主流程。
public final class XReviewGuideUserDefaultsStore: XReviewGuideStore, @unchecked Sendable {
    /// 实际使用的 `UserDefaults` 实例（默认可测时可注入 suite）。
    private let defaults: UserDefaults

    /// 键前缀，与 `XReviewGuideConfig.storagePrefix` 对齐。
    private let prefix: String

    /// JSON 编码器（状态均为 `Codable`）。
    private let encoder = JSONEncoder()

    /// JSON 解码器。
    private let decoder = JSONDecoder()

    /// - Parameters:
    ///   - prefix: 键前缀。
    ///   - defaults: 存储后端，默认 `.standard`。
    public init(prefix: String, defaults: UserDefaults = .standard) {
        self.prefix = prefix
        self.defaults = defaults
    }

    /// 解码 `{prefix}device`；失败或缺失返回空 `XReviewDeviceState`。
    public func loadDevice() -> XReviewDeviceState {
        decode(XReviewDeviceState.self, key: prefix + "device") ?? XReviewDeviceState()
    }

    /// 编码并写入设备态。
    public func saveDevice(_ state: XReviewDeviceState) {
        encode(state, key: prefix + "device")
    }

    /// 解码账号桶；失败或缺失返回空 `XReviewAccountState`。
    public func loadAccount(id: String) -> XReviewAccountState {
        decode(XReviewAccountState.self, key: accountKey(id)) ?? XReviewAccountState()
    }

    /// 编码并写入账号桶。
    public func saveAccount(id: String, _ state: XReviewAccountState) {
        encode(state, key: accountKey(id))
    }

    /// 拼出账号键：`{prefix}account.{id}`。
    private func accountKey(_ id: String) -> String {
        prefix + "account." + id
    }

    /// 将值编码为 Data 写入 UserDefaults；编码失败则不写。
    private func encode<T: Encodable>(_ value: T, key: String) {
        guard let data = try? encoder.encode(value) else { return }
        defaults.set(data, forKey: key)
    }

    /// 从 UserDefaults 解码；无 Data 或解码失败返回 `nil`。
    private func decode<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? decoder.decode(type, from: data)
    }
}
