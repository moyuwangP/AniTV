//
//  SearchFilters.swift
//  AniTV
//
//  Created by Codex on 2026/11/26.
//

import Foundation

nonisolated enum NSFWDisplayMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case off
    case blur
    case on

    var id: String { rawValue }

    var displayTitle: String {
        switch self {
        case .off:
            return "关"
        case .blur:
            return "模糊"
        case .on:
            return "开"
        }
    }
}

extension Notification.Name {
    nonisolated static let nsfwDisplayModeDidChange = Notification.Name("AniTV.nsfwDisplayModeDidChange")
}

nonisolated enum SearchAirQuarter: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case q1 = 1
    case q2 = 2
    case q3 = 3
    case q4 = 4

    var id: Int { rawValue }

    var shortTitle: String {
        "Q\(rawValue)"
    }

    var menuTitle: String {
        switch self {
        case .q1:
            return "Q1（12-2月）"
        case .q2:
            return "Q2（3-5月）"
        case .q3:
            return "Q3（6-8月）"
        case .q4:
            return "Q4（9-11月）"
        }
    }

    static func current(
        for referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> (year: Int, quarter: SearchAirQuarter) {
        let year = calendar.component(.year, from: referenceDate)
        let month = calendar.component(.month, from: referenceDate)

        switch month {
        case 12:
            return (year + 1, .q1)
        case 1, 2:
            return (year, .q1)
        case 3, 4, 5:
            return (year, .q2)
        case 6, 7, 8:
            return (year, .q3)
        default:
            return (year, .q4)
        }
    }

    func next(from year: Int) -> (year: Int, quarter: SearchAirQuarter) {
        switch self {
        case .q1:
            return (year, .q2)
        case .q2:
            return (year, .q3)
        case .q3:
            return (year, .q4)
        case .q4:
            return (year + 1, .q1)
        }
    }
}

nonisolated struct SearchDateYearOption: Identifiable, Hashable, Sendable {
    let year: Int
    let quarters: [SearchAirQuarter]

    var id: Int { year }
}

nonisolated struct SearchDateFilter: Hashable, Sendable {
    let year: Int
    let quarter: SearchAirQuarter?

    var displayTitle: String {
        if let quarter {
            return "\(year) \(quarter.shortTitle)"
        }
        return "\(year)"
    }

    var airDateFilters: [String] {
        switch quarter {
        case nil:
            return [
                Self.formatDate(year: year, month: 1, day: 1, prefix: ">="),
                Self.formatDate(year: year + 1, month: 1, day: 1, prefix: "<")
            ]
        case .q1:
            return [
                Self.formatDate(year: year - 1, month: 12, day: 1, prefix: ">="),
                Self.formatDate(year: year, month: 3, day: 1, prefix: "<")
            ]
        case .q2:
            return [
                Self.formatDate(year: year, month: 3, day: 1, prefix: ">="),
                Self.formatDate(year: year, month: 6, day: 1, prefix: "<")
            ]
        case .q3:
            return [
                Self.formatDate(year: year, month: 6, day: 1, prefix: ">="),
                Self.formatDate(year: year, month: 9, day: 1, prefix: "<")
            ]
        case .q4:
            return [
                Self.formatDate(year: year, month: 9, day: 1, prefix: ">="),
                Self.formatDate(year: year, month: 12, day: 1, prefix: "<")
            ]
        }
    }

    static func latestAvailableQuarter(
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> (year: Int, quarter: SearchAirQuarter) {
        let current = SearchAirQuarter.current(for: referenceDate, calendar: calendar)
        return current.quarter.next(from: current.year)
    }

    static func availableYears(
        referenceDate: Date = Date(),
        calendar: Calendar = .current,
        startYear: Int = 1990
    ) -> [Int] {
        let latestYear = latestAvailableQuarter(referenceDate: referenceDate, calendar: calendar).year
        let upperYear = max(startYear, latestYear)
        return Array((startYear...upperYear).reversed())
    }

    static func availableQuarters(
        for year: Int,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> [SearchAirQuarter] {
        let latest = latestAvailableQuarter(referenceDate: referenceDate, calendar: calendar)
        return quarters(for: year, latest: latest)
    }

    static func availableYearOptions(
        referenceDate: Date = Date(),
        calendar: Calendar = .current,
        startYear: Int = 1990
    ) -> [SearchDateYearOption] {
        let latest = latestAvailableQuarter(referenceDate: referenceDate, calendar: calendar)
        let upperYear = max(startYear, latest.year)
        return (startYear...upperYear).reversed().map { year in
            SearchDateYearOption(
                year: year,
                quarters: quarters(for: year, latest: latest)
            )
        }
    }

    private static func quarters(
        for year: Int,
        latest: (year: Int, quarter: SearchAirQuarter)
    ) -> [SearchAirQuarter] {
        if year < latest.year {
            return SearchAirQuarter.allCases
        }
        if year == latest.year {
            return SearchAirQuarter.allCases.filter { $0.rawValue <= latest.quarter.rawValue }
        }
        return []
    }

    private static func formatDate(year: Int, month: Int, day: Int, prefix: String) -> String {
        let paddedYear = String(format: "%04d", year)
        let paddedMonth = String(format: "%02d", month)
        let paddedDay = String(format: "%02d", day)
        return "\(prefix)\(paddedYear)-\(paddedMonth)-\(paddedDay)"
    }
}

nonisolated enum SearchTagGroup: String, CaseIterable, Identifiable, Hashable, Sendable {
    case genre
    case setting
    case character
    case region
    case emotion
    case source
    case audience
    case rating
    case category
    case technology

    static let r18Tag = "R18"

    var id: String { rawValue }

    var displayTitle: String {
        switch self {
        case .genre:
            return "类型"
        case .setting:
            return "设定"
        case .character:
            return "角色"
        case .region:
            return "地区"
        case .emotion:
            return "情感"
        case .source:
            return "来源"
        case .audience:
            return "受众"
        case .rating:
            return "分级"
        case .category:
            return "分类"
        case .technology:
            return "技术"
        }
    }

    var tags: [String] {
        switch self {
        case .genre:
            return [
                "科幻", "喜剧", "百合", "校园", "惊悚", "后宫", "机战", "悬疑", "恋爱", "奇幻",
                "推理", "运动", "耽美", "音乐", "战斗", "冒险", "萌系", "穿越", "玄幻", "乙女",
                "恐怖", "历史", "日常", "剧情", "武侠", "美食", "职场"
            ]
        case .setting:
            return [
                "魔法少女", "超能力", "偶像", "网游", "末世", "乐队",
                "赛博朋克", "宫廷", "都市", "异世界", "性转", "龙傲天", "凤傲天"
            ]
        case .character:
            return [
                "制服", "兽耳", "伪娘", "吸血鬼", "妹控", "萝莉", "傲娇", "女仆", "巨乳", "电波",
                "动物", "正太", "兄控", "僵尸", "群像", "美少女", "美少年"
            ]
        case .region:
            return [
                "欧美", "日本", "美国", "中国", "法国", "韩国", "俄罗斯", "英国",
                "苏联", "香港", "捷克", "台湾"
            ]
        case .emotion:
            return ["热血", "治愈", "温情", "催泪", "纯爱", "友情", "致郁"]
        case .source:
            return ["原创", "漫画改", "游戏改", "小说改"]
        case .audience:
            return ["BL", "GL", "子供向", "女性向", "少女向", "少年向", "青年向"]
        case .rating:
            return [Self.r18Tag]
        case .category:
            return ["短片", "剧场版", "TV", "OVA", "MV", "CM", "WEB", "PV", "动态漫画"]
        case .technology:
            return ["黑白", "3D", "水墨", "定格", "粘土", "剪纸", "转描", "三渲二"]
        }
    }

    static func availableGroups(for nsfwMode: NSFWDisplayMode) -> [SearchTagGroup] {
        switch nsfwMode {
        case .on:
            return allCases
        case .off, .blur:
            return allCases.filter { $0 != .rating }
        }
    }

    static func effectiveNSFWFilter(mode: NSFWDisplayMode, tags: [String]) -> Bool? {
        switch mode {
        case .off:
            return false
        case .blur:
            return nil
        case .on:
            return tags.contains(r18Tag) ? true : nil
        }
    }
}
