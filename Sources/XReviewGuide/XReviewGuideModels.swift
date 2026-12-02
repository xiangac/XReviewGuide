//
//  XReviewGuideModels.swift
//  XReviewGuide
//
//  【模块】XReviewGuide
//  【职责】持久化与 UI 请求的数据形状：设备态 / 账号态 / code 态 / 版本态 / 满意度请求
//

import Foundation

/// 第一层满意度询问结束后的结果分类（按 code 落盘）。
public enum XReviewSatisfactionOutcome: String, Codable, Sendable {
    /// 用户点关闭或点遮罩离开，未进反馈页、未进好评分流。
    case dismissed
    /// 用户点负向，宿主应打开反馈页。
    case feedback
    /// 用户点正向且走了 `AppStore.requestReview`。
    case positiveNative
    /// 用户点正向且成功打开了 App Store 写评价页。
    case positiveStore
}

/// 设备级状态：跨账号共享的好评分流记录。
///
/// 年配额按本结构上的日期列表在 365 天窗口内计数，不跟某个 `user_*` / `guest_*` 绑定。
public struct XReviewDeviceState: Codable, Sendable, Equatable {
    /// 每次成功进入好评分流（原生评分或商店写评价）的时间点。
    ///
    /// 写入前应先按 365 天窗口剪枝；超出 `maxPositiveRoutesPer365Days` 后正向改走商店。
    public var positiveRouteDates: [Date]

    /// - Parameter positiveRouteDates: 历史好评分流时间；默认空。
    public init(positiveRouteDates: [Date] = []) {
        self.positiveRouteDates = positiveRouteDates
    }
}

/// 某一业务触发 code 在账号桶下的状态。
public struct XReviewCodeState: Codable, Sendable, Equatable {
    /// 冷却截止时刻；在此之前同 code 的自动 `tryPrompt` 应被拒绝。
    ///
    /// 展示时写入软冷却；关闭 / 反馈写入更明确冷却；正向完成后清为 `nil`。
    public var cooldownUntil: Date?

    /// 该 code 是否已走过一次成功的「非常棒」路径。
    ///
    /// 为 `true` 后自动场景不再询问该 code；手动 `promptFromUserAction` 可直接进系统评分而不再占配额。
    public var completedPositive: Bool

    /// 最近一次该 code 满意度询问的结束方式；仅作诊断 / 合并参考。
    public var lastOutcome: XReviewSatisfactionOutcome?

    /// 最近一次标记 `completedPositive` 的时间。
    public var completedAt: Date?

    /// - Parameters:
    ///   - cooldownUntil: 冷却截止。
    ///   - completedPositive: 是否已正向完成。
    ///   - lastOutcome: 最近结束方式。
    ///   - completedAt: 正向完成时间。
    public init(
        cooldownUntil: Date? = nil,
        completedPositive: Bool = false,
        lastOutcome: XReviewSatisfactionOutcome? = nil,
        completedAt: Date? = nil
    ) {
        self.cooldownUntil = cooldownUntil
        self.completedPositive = completedPositive
        self.lastOutcome = lastOutcome
        self.completedAt = completedAt
    }
}

/// 账号 × App 短版本号维度的标记。
///
/// 用于「本版是否已去过商店 / 是否已请求过原生评分」，配合年配额决定是否还自动追问。
public struct XReviewVersionState: Codable, Sendable, Equatable {
    /// 本短版本是否已成功打开过 App Store 写评价页。
    public var openedAppStoreWriteReview: Bool

    /// 本短版本是否已调用过 `AppStore.requestReview`（不保证系统一定弹出）。
    public var positiveNativeRequested: Bool

    /// - Parameters:
    ///   - openedAppStoreWriteReview: 是否已打开写评价页。
    ///   - positiveNativeRequested: 是否已请求原生评分。
    public init(
        openedAppStoreWriteReview: Bool = false,
        positiveNativeRequested: Bool = false
    ) {
        self.openedAppStoreWriteReview = openedAppStoreWriteReview
        self.positiveNativeRequested = positiveNativeRequested
    }
}

/// 账号级状态（按 `user_*` / `guest_*` 分桶持久化）。
public struct XReviewAccountState: Codable, Sendable, Equatable {
    /// 最近一次挂起或结束第一层满意度的时间（跨 code 的粗时间戳）。
    public var lastSatisfactionPromptAt: Date?

    /// 各业务 code → 状态。
    public var codes: [String: XReviewCodeState]

    /// 短版本号 → 本版标记。
    public var versions: [String: XReviewVersionState]

    /// - Parameters:
    ///   - lastSatisfactionPromptAt: 最近询问时间。
    ///   - codes: code 状态表。
    ///   - versions: 版本状态表。
    public init(
        lastSatisfactionPromptAt: Date? = nil,
        codes: [String: XReviewCodeState] = [:],
        versions: [String: XReviewVersionState] = [:]
    ) {
        self.lastSatisfactionPromptAt = lastSatisfactionPromptAt
        self.codes = codes
        self.versions = versions
    }
}

/// 待展示的第一层满意度请求（由宿主或包内 `XReviewSatisfactionView` 消费）。
public struct XReviewSatisfactionRequest: Identifiable, Sendable, Equatable {
    /// 稳定标识；当前等于 `code`，便于 SwiftUI `id` / 动画。
    public let id: String

    /// 触发本次询问的业务 code（如 `streak_7`）。
    public let code: String

    /// 对话框标题。
    public let title: String

    /// 主问题文案。
    public let question: String

    /// 正向按钮文案。
    public let positiveTitle: String

    /// 负向按钮文案。
    public let negativeTitle: String

    /// - Parameters:
    ///   - code: 业务触发 code（同时作为 `id`）。
    ///   - title: 标题。
    ///   - question: 问题。
    ///   - positiveTitle: 正向按钮。
    ///   - negativeTitle: 负向按钮。
    public init(
        code: String,
        title: String,
        question: String,
        positiveTitle: String,
        negativeTitle: String
    ) {
        self.id = code
        self.code = code
        self.title = title
        self.question = question
        self.positiveTitle = positiveTitle
        self.negativeTitle = negativeTitle
    }
}
