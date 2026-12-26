//
//  AppRouter.swift
//  AniTV
//
//  Created by Codex on 2026/5/16.
//

import Foundation
import Combine
import SwiftUI

enum AppRoute: Hashable {
    case animeDetail(Int)
    case characterDetail(Int)
    case episodeDetail(EpisodeDetailRoute)
    case episodePlayer(EpisodePlayerRoute)
}

struct EpisodeDetailRoute: Hashable {
    let episodes: [BgmEpisodeInfo]
    let episodeID: Int
    let sessionTitle: String
    let heroCategoryLine: String
    let stillURL: URL?
    let subjectBackdropURL: URL?
    let bgmPosterURL: URL?
    let inheritedInfoItems: [DetailInfoRowItem]
    let isInitiallyWatched: Bool
    let initialLocalResumeSeconds: Int
    let subjectCollectionType: Int?
}

struct EpisodePlayerRoute: Hashable {
    let episodes: [BgmEpisodeInfo]
    let initialEpisodeID: Int
    let sessionTitle: String
    let initialPlaybackPositionSeconds: Int?
}

@MainActor
final class AppRouter: ObservableObject {
    @Published var selectedCategory: NavigationCategory = .home
    @Published var columnVisibility: NavigationSplitViewVisibility = .detailOnly
    @Published var isSidebarRevealLocked: Bool = false
    @Published var path: [AppRoute] = []
    @Published var playerDismissRefreshToken = 0
    @Published var detailStateRefreshToken = 0

    func showAnimeDetail(_ bgmId: Int) {
        path.append(.animeDetail(bgmId))
    }

    func showCharacterDetail(_ characterID: Int) {
        path.append(.characterDetail(characterID))
    }

    func showEpisodeDetail(_ route: EpisodeDetailRoute) {
        path.append(.episodeDetail(route))
    }

    func showEpisodePlayer(
        episodes: [BgmEpisodeInfo],
        episodeID: Int,
        sessionTitle: String,
        initialPlaybackPositionSeconds: Int?
    ) {
        let route = EpisodePlayerRoute(
            episodes: episodes,
            initialEpisodeID: episodeID,
            sessionTitle: sessionTitle,
            initialPlaybackPositionSeconds: initialPlaybackPositionSeconds
        )
        path.append(.episodePlayer(route))
    }

    func pop() {
        guard !path.isEmpty else { return }
        path.removeLast()
    }

    func notifyPlayerDismissed() {
        playerDismissRefreshToken += 1
    }

    func notifyDetailStateChanged() {
        detailStateRefreshToken += 1
    }
}

enum DeepLinkAction: Equatable, Sendable {
    case animeDetail(Int)
    case playAnime(Int)
}

@MainActor
final class DeepLinkCoordinator: ObservableObject {
    static let shared = DeepLinkCoordinator()

    @Published private(set) var pendingAction: DeepLinkAction?

    private init() {}

    func handle(url: URL) {
        guard url.scheme?.lowercased() == "anitv" else { return }

        let host = url.host?.lowercased() ?? ""
        let pathComponents = url.pathComponents.filter { $0 != "/" }

        switch host {
        case "anime":
            if let rawID = pathComponents.first, let bgmID = Int(rawID) {
                pendingAction = .animeDetail(bgmID)
            }
        case "play":
            if let rawID = pathComponents.first, let bgmID = Int(rawID) {
                pendingAction = .playAnime(bgmID)
            }
        default:
            break
        }
    }

    func consumePendingAction() -> DeepLinkAction? {
        defer { pendingAction = nil }
        return pendingAction
    }
}
