//
//  XReviewGuideConfig.swift
//  XReviewGuide
//
//  【模块】XReviewGuide
//  【职责】双层评分引导的可调参数：商店 ID、存储前缀、冷却天数、年配额、满意度文案
//

import Foundation

/// 双层评分引导配置（值类型，可随宿主注入）。
///
/// 冷却一律按「满 24 小时 × N 天」计算，不用日历日差，避免跨时区 / 夏令时边界歧义。
public struct XReviewGuideConfig: Sendable {
    /// App Store 数字 ID（如 `"1234567890"`）。
    ///
    /// 年配额用尽后「非常棒」会打开写评价页；空字符串或非法时无法打开，调用方不得记完成态。
    public var appStoreID: String

    /// UserDefaults 键前缀（默认 `"x_review."`）。
    ///
    /// 实际键形如：`{prefix}device`、`{prefix}account.{id}`；宿主还可在此前缀下挂自己的计数键。
    public var storagePrefix: String

    /// 第一层**一旦展示**即为该 code 写入的软冷却天数（默认 30）。
    ///
    /// 用于防杀进程后同 code 立刻再弹；不阻挡其它 code。若该 code 已有更长冷却则保留更长者。
    public var minIntervalDays: Int

    /// 用户点关闭 / 遮罩「稍后」后，该 code 的冷却天数（默认 30）。
    public var dismissCooldownDays: Int

    /// 用户点「意见反馈」后，该 code 的冷却天数（默认 60，通常长于 dismiss）。
    public var feedbackCooldownDays: Int

    /// 设备级「好评分流」在滚动 365 天窗口内的上限（默认 3）。
    ///
    /// 每次「非常棒」并成功进入原生评分或商店写评价，记一次；用于感知系统 `requestReview` 配额。
    public var maxPositiveRoutesPer365Days: Int

    /// 满意度对话框主问题文案（副标题位置）。
    public var question: String

    /// 正向按钮文案（如「非常棒！」）。
    public var positiveTitle: String

    /// 负向按钮文案（如「遇到问题 / 意见反馈」）。
    public var negativeTitle: String

    /// 对话框标题（可与 `question` 相同或更短）。
    public var title: String

    /// 创建配置。
    ///
    /// - Parameters:
    ///   - appStoreID: App Store 数字 ID；空则无法打开写评价 URL。
    ///   - storagePrefix: 持久化键前缀。
    ///   - minIntervalDays: 展示即生效的软冷却天数。
    ///   - dismissCooldownDays: 关闭后冷却天数。
    ///   - feedbackCooldownDays: 反馈后冷却天数。
    ///   - maxPositiveRoutesPer365Days: 365 天内好评分流上限。
    ///   - title: 对话框标题。
    ///   - question: 主问题文案。
    ///   - positiveTitle: 正向按钮。
    ///   - negativeTitle: 负向按钮。
    public init(
        appStoreID: String,
        storagePrefix: String = "x_review.",
        minIntervalDays: Int = 30,
        dismissCooldownDays: Int = 30,
        feedbackCooldownDays: Int = 60,
        maxPositiveRoutesPer365Days: Int = 3,
        title: String = "用起来怎么样？",
        question: String = "你觉得这款软件用起来怎么样？",
        positiveTitle: String = "非常棒！",
        negativeTitle: String = "遇到问题 / 意见反馈"
    ) {
        self.appStoreID = appStoreID
        self.storagePrefix = storagePrefix
        self.minIntervalDays = minIntervalDays
        self.dismissCooldownDays = dismissCooldownDays
        self.feedbackCooldownDays = feedbackCooldownDays
        self.maxPositiveRoutesPer365Days = maxPositiveRoutesPer365Days
        self.title = title
        self.question = question
        self.positiveTitle = positiveTitle
        self.negativeTitle = negativeTitle
    }
}
