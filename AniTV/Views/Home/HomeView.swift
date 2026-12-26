//
//  HomeView.swift
//  AniTV
//
//  Created by Feiran Yang on 2026/2/10.
//

import SwiftUI
import Combine
import Kingfisher
import SQLiteData

@MainActor
final class HomeContentStore: ObservableObject {
    @Published var continueWatchingItems: [HomePosterItem] = []
    @Published var isLoadingContinueWatching = false
    @Published var isLoadingMoreContinueWatching = false
    @Published var trendingItems: [HomePosterItem] = []
    @Published var isLoadingTrending = true
    @Published var isLoadingMoreTrending = false

    private let service = HomeContentService()
    private var hasLoaded = false
    private var profile: UserProfile?
    private var continueWatchingOffset = 0
    private var canLoadMoreContinueWatching = true
    private let continueWatchingPageSize = 12
    private var trendingOffset = 0
    private var canLoadMoreTrending = true
    private let trendingPageSize = 12

    var shouldShowContinueWatching: Bool {
        isLoadingContinueWatching || !continueWatchingItems.isEmpty
    }

    func loadIfNeeded(database: any DatabaseWriter) async {
        guard !hasLoaded else { return }
        hasLoaded = true
        print("[HomeContentStore] Start loading home content")
        await load(database: database)
    }

    func load(database: any DatabaseWriter) async {
        do {
            profile = try await AniTVDatabase.currentUserProfile(in: database)
        } catch {
            print("[HomeContentStore] Failed to load current profile: \(error)")
            profile = nil
        }

        async let trendingTask: () = loadInitialTrending()
        async let continueWatchingTask: () = loadContinueWatching(database: database)
        _ = await (trendingTask, continueWatchingTask)
    }

    func loadMoreTrendingIfNeeded(currentItem: HomePosterItem) async {
        guard currentItem.id == trendingItems.last?.id else { return }
        guard canLoadMoreTrending, !isLoadingTrending, !isLoadingMoreTrending else { return }

        isLoadingMoreTrending = true
        defer { isLoadingMoreTrending = false }

        do {
            let newItems = try await service.fetchTrendingPosterItems(
                limit: trendingPageSize,
                offset: trendingOffset
            )
            canLoadMoreTrending = newItems.count == trendingPageSize
            trendingOffset += newItems.count

            withAnimation(.easeInOut(duration: 0.25)) {
                appendUniqueTrendingItems(newItems)
            }
        } catch {
            print("[HomeContentStore] Failed to load more trending subjects: \(error)")
        }
    }

    func loadMoreContinueWatchingIfNeeded(currentItem: HomePosterItem, database: any DatabaseWriter) async {
        guard currentItem.id == continueWatchingItems.last?.id else { return }
        guard canLoadMoreContinueWatching, !isLoadingContinueWatching, !isLoadingMoreContinueWatching else { return }
        guard let profile, profile.isAuthenticated else { return }

        isLoadingMoreContinueWatching = true
        defer { isLoadingMoreContinueWatching = false }

        do {
            let newItems = try await service.refreshContinueWatching(
                profile: profile,
                limit: continueWatchingPageSize,
                offset: continueWatchingOffset,
                database: database
            )
            canLoadMoreContinueWatching = newItems.count == continueWatchingPageSize
            continueWatchingOffset += newItems.count

            withAnimation(.easeInOut(duration: 0.25)) {
                appendUniqueContinueWatchingItems(newItems)
            }
        } catch {
            print("[HomeContentStore] Failed to load more continue watching subjects: \(error)")
        }
    }

    func refreshContinueWatching(database: any DatabaseWriter) async {
        do {
            profile = try await AniTVDatabase.currentUserProfile(in: database)
        } catch {
            print("[HomeContentStore] Failed to reload current profile: \(error)")
            profile = nil
        }

        guard let profile,
              profile.isAuthenticated,
              let bgmUserID = profile.effectiveBgmUserID else {
            continueWatchingItems = []
            isLoadingContinueWatching = false
            isLoadingMoreContinueWatching = false
            continueWatchingOffset = 0
            canLoadMoreContinueWatching = false
            TopShelfSharedStore.saveSnapshot(continueWatching: [])
            return
        }

        isLoadingContinueWatching = true
        isLoadingMoreContinueWatching = false
        continueWatchingOffset = 0
        canLoadMoreContinueWatching = true
        print("[HomeContentStore] Refreshing continue watching for bgm user \(bgmUserID)")

        do {
            let remoteItems = try await service.refreshContinueWatching(
                profile: profile,
                limit: continueWatchingPageSize,
                offset: continueWatchingOffset,
                database: database
            )
            withAnimation(.easeInOut(duration: 0.28)) {
                continueWatchingItems = remoteItems
                continueWatchingOffset = remoteItems.count
                canLoadMoreContinueWatching = remoteItems.count == continueWatchingPageSize
                isLoadingContinueWatching = false
            }
            TopShelfSharedStore.saveSnapshot(continueWatching: remoteItems.map { $0.toTopShelfEntry() })
        } catch {
            print("[HomeContentStore] Failed to refresh continue watching: \(error)")
            withAnimation(.easeInOut(duration: 0.2)) {
                isLoadingContinueWatching = false
                canLoadMoreContinueWatching = false
            }
        }
    }

    private func loadContinueWatching(database: any DatabaseWriter) async {
        guard let profile,
              profile.isAuthenticated,
              let bgmUserID = profile.effectiveBgmUserID else {
            print("[credentials] \(profile?.refreshToken), \(profile?.expiresAt)")
            print("[HomeContentStore] Skip continue watching for guest profile")
            continueWatchingItems = []
            isLoadingContinueWatching = false
            isLoadingMoreContinueWatching = false
            continueWatchingOffset = 0
            canLoadMoreContinueWatching = false
            TopShelfSharedStore.saveSnapshot(continueWatching: [])
            return
        }

        isLoadingContinueWatching = true
        continueWatchingOffset = 0
        canLoadMoreContinueWatching = true
        print("[HomeContentStore] Loading continue watching for bgm user \(bgmUserID)")

        do {
            let cachedItems = try await service.cachedContinueWatching(
                bgmUserID: bgmUserID,
                database: database
            )
            if !cachedItems.isEmpty {
                withAnimation(.easeInOut(duration: 0.25)) {
                    continueWatchingItems = cachedItems
                }
                TopShelfSharedStore.saveSnapshot(continueWatching: cachedItems.map { $0.toTopShelfEntry() })
            }
        } catch {
            print("[HomeContentStore] Failed to load cached collections: \(error)")
        }

        do {
            let remoteItems = try await service.refreshContinueWatching(
                profile: profile,
                limit: continueWatchingPageSize,
                offset: continueWatchingOffset,
                database: database
            )
            withAnimation(.easeInOut(duration: 0.28)) {
                continueWatchingItems = remoteItems
                continueWatchingOffset = remoteItems.count
                canLoadMoreContinueWatching = remoteItems.count == continueWatchingPageSize
                isLoadingContinueWatching = false
            }
            TopShelfSharedStore.saveSnapshot(continueWatching: remoteItems.map { $0.toTopShelfEntry() })
        } catch {
            print("[HomeContentStore] Failed to refresh collections: \(error)")
            withAnimation(.easeInOut(duration: 0.2)) {
                isLoadingContinueWatching = false
                canLoadMoreContinueWatching = false
            }
        }
    }

    private func loadInitialTrending() async {
        isLoadingTrending = true
        trendingOffset = 0
        canLoadMoreTrending = true
        print("[HomeContentStore] Loading trending subjects")

        do {
            let items = try await service.fetchTrendingPosterItems(
                limit: trendingPageSize,
                offset: trendingOffset
            )
            print("[HomeContentStore] Loaded \(items.count) trending subjects")
            canLoadMoreTrending = items.count == trendingPageSize
            trendingOffset = items.count

            withAnimation(.easeInOut(duration: 0.25)) {
                trendingItems = items
                isLoadingTrending = false
            }
            TopShelfSharedStore.saveSnapshot(recommended: items.map { $0.toTopShelfEntry() })
        } catch {
            print("[HomeContentStore] Failed to load trending subjects: \(error)")
            isLoadingTrending = false
            canLoadMoreTrending = false
        }
    }

    private func appendUniqueTrendingItems(_ newItems: [HomePosterItem]) {
        var existingIDs = Set(trendingItems.map(\.id))
        for item in newItems where existingIDs.insert(item.id).inserted {
            trendingItems.append(item)
        }
    }

    private func appendUniqueContinueWatchingItems(_ newItems: [HomePosterItem]) {
        var existingIDs = Set(continueWatchingItems.map(\.id))
        for item in newItems where existingIDs.insert(item.id).inserted {
            continueWatchingItems.append(item)
        }
    }
}

enum HomeStage: Equatable {
    case hero
    case browse
}

struct HomeHeroMotionMetrics: Equatable {
    let screenHeight: CGFloat
    let heroOverlayHeight: CGFloat
    let browseIndicatorTopY: CGFloat
    let indicatorHeroGap: CGFloat
    let heroBrowsePeekHeight: CGFloat
    let browsePeekOffsetY: CGFloat
    let heroDismissScrollDistance: CGFloat

    init(screenHeight: CGFloat) {
        let safeHeight = max(screenHeight, 1)
        self.screenHeight = safeHeight
        self.heroOverlayHeight = max(540, safeHeight * 0.70)
        self.browseIndicatorTopY = min(max((safeHeight * 0.12).rounded(), 110), 150)
        self.indicatorHeroGap = 18
        self.heroBrowsePeekHeight = max(80, self.browseIndicatorTopY - self.indicatorHeroGap)
        self.browsePeekOffsetY = max(0, self.heroOverlayHeight - self.browseIndicatorTopY)
        self.heroDismissScrollDistance = max(120, self.heroBrowsePeekHeight * 1.4)
    }

    func heroStageOffset(for stage: HomeStage) -> CGFloat {
        switch stage {
        case .hero:
            return 0
        case .browse:
            return -(screenHeight - heroBrowsePeekHeight)
        }
    }

    func heroBrowseDismissOffset(browseScrollOffset: CGFloat) -> CGFloat {
        let clamped = max(0, browseScrollOffset)
        guard heroDismissScrollDistance > 0 else { return -heroBrowsePeekHeight }
        let t = min(clamped / heroDismissScrollDistance, 1)
        let eased = 1 - (1 - t) * (1 - t)
        return -heroBrowsePeekHeight * eased
    }

    func browseStageOffset(for stage: HomeStage) -> CGFloat {
        stage == .browse ? 0 : browsePeekOffsetY
    }

    func heroOverlayOffset(for stage: HomeStage) -> CGFloat {
        switch stage {
        case .hero:
            return 0
        case .browse:
            return -(heroOverlayHeight + 24)
        }
    }
}

struct HomeView: View {
    @Binding var columnVisibility: NavigationSplitViewVisibility
    @Binding var isSidebarRevealLocked: Bool
    let openAnimeDetail: (Int) -> Void
    let continueWatchingRefreshToken: Int
    let openEpisodePlayer: ([BgmEpisodeInfo], BgmEpisodeInfo, String, Int?) -> Void

    init(
        columnVisibility: Binding<NavigationSplitViewVisibility> = .constant(.detailOnly),
        isSidebarRevealLocked: Binding<Bool> = .constant(false),
        openAnimeDetail: @escaping (Int) -> Void,
        continueWatchingRefreshToken: Int = 0,
        openEpisodePlayer: @escaping ([BgmEpisodeInfo], BgmEpisodeInfo, String, Int?) -> Void = { _, _, _, _ in }
    ) {
        self._columnVisibility = columnVisibility
        self._isSidebarRevealLocked = isSidebarRevealLocked
        self.openAnimeDetail = openAnimeDetail
        self.continueWatchingRefreshToken = continueWatchingRefreshToken
        self.openEpisodePlayer = openEpisodePlayer
    }

    private var stageTransitionAnimation: Animation {
        .spring(response: 0.58, dampingFraction: 0.90)
    }

    @Environment(\.resetFocus) private var resetFocus
    @Dependency(\.defaultDatabase) private var database
    @StateObject private var store = HomeContentStore()
    @ObservedObject private var heroStore = HeroCarouselStore.shared
    @State private var loadTask: Task<Void, Never>?
    @State private var stage: HomeStage = .hero
    @State private var verticalScrollPosition = ScrollPosition(edge: .top)
    @State private var browseScrollOffset: CGFloat = 0
    @State private var stageFocusTask: Task<Void, Never>?
    @State private var hasAppearedOnce = false
    @State private var lastFocusedContinueWatchingID: Int?
    @State private var lastFocusedTrendingID: Int?
    @State private var preferredHeroFocusTarget: HeroActionButtonFocus = .play
    @State private var isHeroFocused = false
    @State private var isPreviousTriggerSuppressed = false
    @State private var isSidebarTransitionLocked = false
    @FocusState private var focusedHeroButton: HeroActionButtonFocus?
    @FocusState private var focusedContinueWatchingID: Int?
    @FocusState private var focusedTrendingID: Int?
    @Namespace private var heroFocusScope

    private var shouldLockSidebar: Bool {
        stage == .browse || isSidebarTransitionLocked
    }

    private var hasBrowseContent: Bool {
        !heroStore.isLoading && (!store.continueWatchingItems.isEmpty || !store.trendingItems.isEmpty)
    }

    private var isAnyBrowseItemFocused: Bool {
        focusedContinueWatchingID != nil || focusedTrendingID != nil
    }

    var body: some View {
        GeometryReader { proxy in
            let metrics = HomeHeroMotionMetrics(screenHeight: proxy.size.height)
            let stageHeroOffset = metrics.heroStageOffset(for: stage)
            let browseDismissOffset = stage == .browse
                ? metrics.heroBrowseDismissOffset(browseScrollOffset: browseScrollOffset)
                : 0

            ZStack(alignment: .top) {
                // Layer 1: Fixed-size Hero backdrop + softened bottom gradient (dual decoupled offsets)
                ZStack {
                    HeroCarouselView(
                        size: proxy.size,
                        openAnimeDetail: openAnimeDetail,
                        isCarouselActive: stage == .hero && isHeroFocused
                    )

                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: .black.opacity(0.14), location: 0.55),
                            .init(color: .black.opacity(0.40), location: 0.86),
                            .init(color: .black.opacity(0.68), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .allowsHitTesting(false)
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipped()
                .offset(y: stageHeroOffset)
                .animation(stageTransitionAnimation, value: stage)
                .offset(y: browseDismissOffset)

                LinearGradient(
                    colors: [
                        .clear,
                        .black.opacity(0.18),
                        .black.opacity(0.42)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(width: proxy.size.width, height: proxy.size.height * 0.48)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .allowsHitTesting(false)
                .opacity(stage == .hero ? 1 : 0)
                .animation(stageTransitionAnimation, value: stage)

                // Layer 2: Browse stage (indicator + Continue Watching + Trending)
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        Color.clear
                            .frame(height: metrics.browseIndicatorTopY)

                        if heroStore.items.count > 1 {
                            CustomIndexBar(
                                numberOfPages: heroStore.items.count,
                                currentPage: heroStore.selection,
                                duration: 10,
                                isActive: stage == .hero && isHeroFocused
                            )
                            .frame(maxWidth: .infinity, alignment: .center)
                            .allowsHitTesting(false)
                            .accessibilityIdentifier("home_hero_indicator")
                        }

                        if !heroStore.isLoading {
                            if store.shouldShowContinueWatching {
                                HomePosterShelfView(
                                    title: "继续观看",
                                    items: store.continueWatchingItems,
                                    isLoading: store.isLoadingContinueWatching,
                                    availableWidth: proxy.size.width,
                                    focusedItemID: $focusedContinueWatchingID,
                                    openAnimeDetail: openAnimeDetail,
                                    onItemAppear: { item in
                                        Task {
                                            await store.loadMoreContinueWatchingIfNeeded(
                                                currentItem: item,
                                                database: database
                                            )
                                        }
                                    },
                                    showsLoadingTail: store.isLoadingMoreContinueWatching,
                                    onMoveUpToHero: returnToHeroStage
                                )
                                .transition(.opacity.combined(with: .move(edge: .top)))
                            }

                            HomePosterShelfView(
                                title: "热门条目",
                                items: store.trendingItems,
                                isLoading: store.isLoadingTrending,
                                availableWidth: proxy.size.width,
                                focusedItemID: $focusedTrendingID,
                                openAnimeDetail: openAnimeDetail,
                                onItemAppear: { item in
                                    Task {
                                        await store.loadMoreTrendingIfNeeded(currentItem: item)
                                    }
                                },
                                showsLoadingTail: store.isLoadingMoreTrending,
                                isTopmostSection: !store.shouldShowContinueWatching,
                                onMoveUpToHero: returnToHeroStage
                            )
                            .padding(.top, store.shouldShowContinueWatching ? 10 : 0)
                            .transition(.opacity)
                        }
                    }
                    .frame(width: proxy.size.width, alignment: .leading)
                    .padding(.bottom, 80)
                    .background(VerticalScrollViewInteractionBridge(isEnabled: stage == .browse))
                }
                .scrollPosition($verticalScrollPosition)
                .onScrollGeometryChange(for: CGFloat.self) { geometry in
                    max(0, geometry.contentOffset.y)
                } action: { _, newValue in
                    if stage == .browse {
                        browseScrollOffset = newValue
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
                .offset(y: metrics.browseStageOffset(for: stage))
                .animation(stageTransitionAnimation, value: stage)

                // Layer 3: Hero overlay stage (title, description, action buttons)
                ZStack(alignment: .bottomLeading) {
                    if let item = heroStore.currentItem {
                        let epStatus = heroStore.watchingStatusBySubjectID[item.id]
                        let isWatching = (heroStore.currentProfile?.isAuthenticated == true) && (epStatus != nil)
                        let playTitle: String = {
                            if let epStatus, epStatus > 0 {
                                return "第\(epStatus + 1)集"
                            }
                            return "立即播放"
                        }()
                        let itemDescription = heroStore.displayDescription(for: item)

                        HomeHeroOverlayView(
                            item: item,
                            itemCount: heroStore.items.count,
                            selection: heroStore.selection,
                            isWatching: isWatching,
                            playTitle: playTitle,
                            description: itemDescription,
                            onPlay: { handleHeroPlay(for: item) },
                            onToggleWatching: { handleHeroToggleWatching(for: item) },
                            openAnimeDetail: openAnimeDetail,
                            onMoveToPrevious: {
                                heroStore.moveSelection(by: -1)
                            },
                            onMoveToNext: {
                                heroStore.moveSelection(by: 1)
                            },
                            onMoveDown: enterBrowseStage,
                            isPreviousTriggerEnabled: stage == .hero && !isPreviousTriggerSuppressed,
                            focusedButton: $focusedHeroButton,
                            defaultFocusScope: heroFocusScope,
                            preferredFocusTarget: preferredHeroFocusTarget,
                            onActionFocused: rememberHeroActionFocused,
                            onFocusChange: { isHeroFocused = $0 },
                            prefersDefaultFocus: stage == .hero
                        )
                        .frame(maxWidth: proxy.size.width * 0.58, alignment: .leading)
                        .padding(.leading, 80)
                        .focusScope(heroFocusScope)
                        .focusSection()
                        .transition(.opacity.combined(with: .move(edge: .leading)))
                    }
                }
                .frame(height: metrics.heroOverlayHeight, alignment: .bottomLeading)
                .frame(width: proxy.size.width, alignment: .bottomLeading)
                .offset(y: metrics.heroOverlayOffset(for: stage))
                .animation(stageTransitionAnimation, value: stage)
                .disabled(stage != .hero)
                .allowsHitTesting(stage == .hero)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
            .clipped()
        }
        .background(Color.black.ignoresSafeArea())
        .ignoresSafeArea()
        .toolbar(shouldLockSidebar ? .hidden : .automatic, for: .navigationBar)
        .onAppear {
            if !hasAppearedOnce {
                hasAppearedOnce = true
                stage = .hero
                browseScrollOffset = 0
                verticalScrollPosition.scrollTo(y: 0)
                if !heroStore.isLoading {
                    scheduleHeroFocus()
                }
            }
            syncSidebarLockState()
            guard loadTask == nil else { return }
            loadTask = Task {
                async let heroTask: () = heroStore.loadIfNeeded(database: database)
                async let homeTask: () = store.loadIfNeeded(database: database)
                _ = await (heroTask, homeTask)
                await MainActor.run {
                    loadTask = nil
                }
            }
        }
        .onDisappear {
            stageFocusTask?.cancel()
            isSidebarTransitionLocked = false
            isSidebarRevealLocked = false
        }
        .onChange(of: columnVisibility) { _, newVisibility in
            if shouldLockSidebar && newVisibility != .detailOnly {
                columnVisibility = .detailOnly
            }
        }
        .onExitCommand {
            if stage == .browse {
                returnToHeroStage()
            } else if !shouldLockSidebar {
                withAnimation(.easeInOut(duration: 0.25)) {
                    columnVisibility = .all
                }
            }
        }
        .onChange(of: heroStore.isLoading) { _, isLoading in
            guard !isLoading, stage == .hero, focusedHeroButton == nil else { return }
            scheduleHeroFocus()
        }
        .onChange(of: focusedContinueWatchingID) { _, newID in
            guard let newID else { return }
            lastFocusedContinueWatchingID = newID
            if stage == .browse && browseScrollOffset > 1 {
                withAnimation(.spring(response: 0.42, dampingFraction: 0.90)) {
                    verticalScrollPosition.scrollTo(y: 0)
                }
            }
        }
        .onChange(of: focusedTrendingID) { _, newID in
            guard let newID else { return }
            lastFocusedTrendingID = newID
        }
        .onChange(of: continueWatchingRefreshToken) { _, _ in
            Task {
                await store.refreshContinueWatching(database: database)
                await heroStore.reloadWatchingStatus(database: database)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .userProfileDidChange)) { _ in
            Task {
                await store.refreshContinueWatching(database: database)
                await heroStore.reloadWatchingStatus(database: database)
            }
        }
    }

    private func syncSidebarLockState() {
        let shouldLock = shouldLockSidebar
        if isSidebarRevealLocked != shouldLock {
            isSidebarRevealLocked = shouldLock
        }
        if shouldLock && columnVisibility != .detailOnly {
            columnVisibility = .detailOnly
        }
    }

    private func enterBrowseStage() {
        guard stage == .hero, hasBrowseContent else { return }
        stageFocusTask?.cancel()
        if let currentButton = focusedHeroButton, currentButton != .previousTrigger {
            preferredHeroFocusTarget = currentButton
        }
        isPreviousTriggerSuppressed = true
        isSidebarTransitionLocked = true
        syncSidebarLockState()
        focusedHeroButton = nil
        browseScrollOffset = 0
        verticalScrollPosition.scrollTo(y: 0)
        withAnimation(stageTransitionAnimation) {
            stage = .browse
        }
        stageFocusTask = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled, stage == .browse else { return }
            focusTopmostBrowseItem()
            verticalScrollPosition.scrollTo(y: 0)
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled, stage == .browse else { return }
            if !isAnyBrowseItemFocused {
                focusTopmostBrowseItem()
            }
            if browseScrollOffset > 1 {
                verticalScrollPosition.scrollTo(y: 0)
            }
            try? await Task.sleep(for: .milliseconds(140))
            guard !Task.isCancelled, stage == .browse else { return }
            if !isAnyBrowseItemFocused {
                focusTopmostBrowseItem()
            }
            stageFocusTask = nil
        }
    }

    private func focusTopmostBrowseItem() {
        if store.shouldShowContinueWatching && !store.continueWatchingItems.isEmpty {
            if let lastID = lastFocusedContinueWatchingID,
               store.continueWatchingItems.contains(where: { $0.id == lastID }) {
                focusedContinueWatchingID = lastID
            } else {
                focusedContinueWatchingID = store.continueWatchingItems.first?.id
            }
        } else if !store.trendingItems.isEmpty {
            if let lastID = lastFocusedTrendingID,
               store.trendingItems.contains(where: { $0.id == lastID }) {
                focusedTrendingID = lastID
            } else {
                focusedTrendingID = store.trendingItems.first?.id
            }
        }
    }

    private func returnToHeroStage() {
        guard stage == .browse else { return }
        stageFocusTask?.cancel()
        if let currentContinueID = focusedContinueWatchingID {
            lastFocusedContinueWatchingID = currentContinueID
        }
        if let currentTrendingID = focusedTrendingID {
            lastFocusedTrendingID = currentTrendingID
        }
        isPreviousTriggerSuppressed = true
        isSidebarTransitionLocked = true
        syncSidebarLockState()
        verticalScrollPosition.scrollTo(y: 0)
        withAnimation(stageTransitionAnimation) {
            browseScrollOffset = 0
            stage = .hero
            focusedContinueWatchingID = nil
            focusedTrendingID = nil
            focusedHeroButton = preferredHeroFocusTarget
        }
        stageFocusTask = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled, stage == .hero else { return }
            if focusedHeroButton == nil {
                focusedHeroButton = preferredHeroFocusTarget
            }
            try? await Task.sleep(for: .milliseconds(70))
            guard !Task.isCancelled, stage == .hero else { return }
            if focusedHeroButton == nil {
                focusedHeroButton = preferredHeroFocusTarget
            }
            try? await Task.sleep(for: .milliseconds(160))
            guard !Task.isCancelled, stage == .hero else { return }
            if focusedHeroButton == nil {
                focusedHeroButton = preferredHeroFocusTarget
            }
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled, stage == .hero else { return }
            isPreviousTriggerSuppressed = false
            isSidebarTransitionLocked = false
            syncSidebarLockState()
            stageFocusTask = nil
        }
    }

    private func scheduleHeroFocus() {
        guard stage == .hero, !isHeroFocused else { return }
        stageFocusTask?.cancel()
        stageFocusTask = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled, stage == .hero, focusedHeroButton == nil else { return }
            focusedHeroButton = preferredHeroFocusTarget
            resetFocus(in: heroFocusScope)
            try? await Task.sleep(for: .milliseconds(70))
            guard !Task.isCancelled, stage == .hero else { return }
            if focusedHeroButton == nil {
                focusedHeroButton = preferredHeroFocusTarget
            }
            isPreviousTriggerSuppressed = false
            isSidebarTransitionLocked = false
            syncSidebarLockState()
            stageFocusTask = nil
        }
    }

    private func rememberHeroActionFocused(_ target: HeroActionButtonFocus) {
        preferredHeroFocusTarget = target
    }

    private func handleHeroPlay(for item: AnimeSubject) {
        Task {
            let epStatus = heroStore.watchingStatusBySubjectID[item.id] ?? 0
            do {
                let response = try await BangumiRepository().getEpisodes(id: item.id)
                let episodes = response.data
                guard !episodes.isEmpty else {
                    openAnimeDetail(item.id)
                    return
                }

                let targetEpisode: BgmEpisodeInfo
                if epStatus > 0 {
                    let targetSort = Double(epStatus + 1)
                    targetEpisode = episodes.first(where: {
                        ($0.ep > 0 ? $0.ep : $0.sort) == targetSort
                    }) ?? (episodes.indices.contains(epStatus) ? episodes[epStatus] : episodes.first!)
                } else {
                    targetEpisode = episodes.first!
                }

                var resumeSeconds: Int? = nil
                if let profile = try? await AniTVDatabase.currentUserProfile(in: database),
                   profile.isAuthenticated,
                   let bgmUserID = profile.effectiveBgmUserID {
                    if let watchState = try? await AniTVDatabase.localEpisodeWatchState(
                        bgmUserID: bgmUserID,
                        episodeID: targetEpisode.id,
                        in: database
                    ), watchState.playheadSeconds > 0 {
                        resumeSeconds = watchState.playheadSeconds
                    }
                }

                let displayName = !item.titleTranslate.zhHans.isEmpty ? item.titleTranslate.zhHans : item.title
                await MainActor.run {
                    openEpisodePlayer(episodes, targetEpisode, displayName, resumeSeconds)
                }
            } catch {
                print("[HomeView] Failed to prepare hero playback: \(error)")
                openAnimeDetail(item.id)
            }
        }
    }

    private func handleHeroToggleWatching(for item: AnimeSubject) {
        Task {
            await heroStore.toggleWatchingState(for: item.id) {
                Task {
                    await store.refreshContinueWatching(database: database)
                }
            }
        }
    }
}

private struct HomeDebugStatusView: View {
    @ObservedObject var store: HomeContentStore

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Home Debug")
                .font(.headline.weight(.bold))
            Text("continue: \(store.continueWatchingItems.count)  loading: \(store.isLoadingContinueWatching)")
                .font(.caption.monospaced())
            Text("trending: \(store.trendingItems.count)  loading: \(store.isLoadingTrending)  more: \(store.isLoadingMoreTrending)")
                .font(.caption.monospaced())
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 80)
        .padding(.top, 18)
        .padding(.bottom, 8)
    }
}

private struct HomeHeroOverlayView: View {
    let item: AnimeSubject
    let itemCount: Int
    let selection: Int
    let isWatching: Bool
    let playTitle: String
    let description: String
    let onPlay: () -> Void
    let onToggleWatching: () -> Void
    let openAnimeDetail: (Int) -> Void
    let onMoveToPrevious: () -> Void
    let onMoveToNext: () -> Void
    var onMoveDown: () -> Void = {}
    var isPreviousTriggerEnabled: Bool = true
    var focusedButton: FocusState<HeroActionButtonFocus?>.Binding
    let defaultFocusScope: Namespace.ID
    let preferredFocusTarget: HeroActionButtonFocus
    let onActionFocused: (HeroActionButtonFocus) -> Void
    let onFocusChange: (Bool) -> Void
    let prefersDefaultFocus: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if item.endDate == nil, let airDate = item.startDate {
                NewArrivalPill(text: airDate.formatted(.dateTime.weekday(.wide)))
            }

            VStack(alignment: .leading, spacing: 14) {
                Text(item.titleTranslate.zhHans.isEmpty ? item.title : item.titleTranslate.zhHans)
                    .font(.system(size: 64, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .shadow(color: .black.opacity(0.3), radius: 8, y: 4)

                HStack(spacing: 14) {
                    Text(String(format: "%.1f", item.score))
                    Text(item.type.uppercased())
                }
                .font(.headline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.82))

                Text(description)
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.76))
                    .lineLimit(3)
                    .truncationMode(.tail)
                    .frame(maxWidth: 760, alignment: .leading)
            }

            ActionButtonsView(
                focusedButton: focusedButton,
                anime: item,
                playTitle: playTitle,
                onPlay: onPlay,
                isWatching: isWatching,
                onToggleWatching: onToggleWatching,
                openAnimeDetail: openAnimeDetail,
                onMoveToPrevious: onMoveToPrevious,
                onMoveToNext: onMoveToNext,
                onMoveDown: onMoveDown,
                isPreviousTriggerEnabled: isPreviousTriggerEnabled,
                defaultFocusScope: defaultFocusScope,
                preferredFocusTarget: preferredFocusTarget,
                onActionFocused: onActionFocused,
                onFocusChange: onFocusChange,
                prefersDefaultFocus: prefersDefaultFocus
            )
            .padding(.leading, -16)
        }
    }
}

private struct HomePosterShelfView: View {
    let title: String
    let items: [HomePosterItem]
    let isLoading: Bool
    let availableWidth: CGFloat
    var focusedItemID: FocusState<Int?>.Binding
    let openAnimeDetail: (Int) -> Void
    var onItemAppear: ((HomePosterItem) -> Void)?
    var showsLoadingTail = false
    var isTopmostSection = false
    var onMoveUpToHero: () -> Void = {}

    @State private var scrolledItemID: Int?
    @State private var manualLeadingItemID: Int?
    @State private var isTitleLifted: Bool = false

    private var effectiveLeadingItemID: Int? {
        manualLeadingItemID ?? scrolledItemID ?? items.first?.id
    }

    private func updateTitleLiftState(for itemID: Int?) {
        guard let itemID else {
            return
        }

        guard let newIndex = items.firstIndex(where: { $0.id == itemID }) else {
            return
        }

        let leadingID = effectiveLeadingItemID
        let leadingIndex = items.firstIndex(where: { $0.id == leadingID }) ?? 0

        if newIndex <= leadingIndex {
            manualLeadingItemID = itemID
            if !isTitleLifted {
                isTitleLifted = true
            }
        } else {
            if isTitleLifted {
                isTitleLifted = false
            }
        }
    }

    var body: some View {
        if title == "热门条目" {
            HomePosterGridSection(
                title: title,
                items: items,
                isLoading: isLoading,
                availableWidth: availableWidth,
                focusedItemID: focusedItemID,
                openAnimeDetail: openAnimeDetail,
                onItemAppear: onItemAppear,
                showsLoadingTail: showsLoadingTail,
                isTopmostSection: isTopmostSection,
                onMoveUpToHero: onMoveUpToHero
            )
        } else {
            VStack(alignment: .leading, spacing: 18) {
                Text(title)
                    .font(.system(size: 38, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 80)
                    .offset(y: isTitleLifted ? -16 : 0)
                    .animation(.interactiveSpring(response: 0.35, dampingFraction: 0.82), value: isTitleLifted)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 40) {
                        if isLoading && items.isEmpty {
                            ForEach(0..<7, id: \.self) { _ in
                                HomePosterSkeletonCard()
                            }
                        } else {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                HomePosterCard(item: item) {
                                    openAnimeDetail(item.id)
                                }
                                .id(item.id)
                                .accessibilityIdentifier("home_continue_card_\(index)")
                                .focused(focusedItemID, equals: item.id)
                                .onMoveCommand { direction in
                                    if direction == .up {
                                        onMoveUpToHero()
                                    }
                                }
                                .onAppear {
                                    onItemAppear?(item)
                                }
                            }
                        }

                        if showsLoadingTail {
                            HomePosterSkeletonCard()
                        }
                    }
                    .padding(.leading, 80)
                    .padding(.trailing, 80)
                    .padding(.bottom, 54)
                    .padding(.top, 54)
                    .scrollTargetLayout()
                }
                .scrollPosition(id: $scrolledItemID)
                .frame(height: 460)
                .onChange(of: scrolledItemID) { _, newScrolledID in
                    guard let newScrolledID else { return }
                    manualLeadingItemID = newScrolledID
                    updateTitleLiftState(for: focusedItemID.wrappedValue)
                }
                .onChange(of: focusedItemID.wrappedValue) { _, newID in
                    if let newID {
                        updateTitleLiftState(for: newID)
                    } else {
                        Task {
                            try? await Task.sleep(nanoseconds: 50_000_000)
                            if focusedItemID.wrappedValue == nil && isTitleLifted {
                                isTitleLifted = false
                            }
                        }
                    }
                }
            }
            .padding(.top, 20)
            .focusSection()
            .onMoveCommand { direction in
                if direction == .up {
                    onMoveUpToHero()
                }
            }
        }
    }
}

private struct HomePosterGridSection: View {
    let title: String
    let items: [HomePosterItem]
    let isLoading: Bool
    let availableWidth: CGFloat
    var focusedItemID: FocusState<Int?>.Binding
    let openAnimeDetail: (Int) -> Void
    var onItemAppear: ((HomePosterItem) -> Void)?
    var showsLoadingTail = false
    var isTopmostSection = false
    var onMoveUpToHero: () -> Void = {}

    @State private var isTitleLifted: Bool = false

    private let columnCount = 6
    private let posterWidth: CGFloat = 258
    private let horizontalPadding: CGFloat = 80
    private let minimumColumnSpacing: CGFloat = 36
    private let rowSpacing: CGFloat = 36

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(title)
                .font(.system(size: 38, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, horizontalPadding)
                .offset(y: isTitleLifted ? -16 : 0)
                .animation(.interactiveSpring(response: 0.35, dampingFraction: 0.82), value: isTitleLifted)

            LazyVStack(alignment: .leading, spacing: rowSpacing) {
                ForEach(0..<rowCount, id: \.self) { row in
                    HStack(alignment: .top, spacing: columnSpacing(for: availableWidth)) {
                        ForEach(0..<columnCount, id: \.self) { column in
                            gridCell(at: row * columnCount + column)
                        }
                    }
                    .frame(width: contentWidth(for: availableWidth), alignment: .leading)
                }
            }
            .padding(.horizontal, horizontalPadding)
        }
        .frame(width: availableWidth, alignment: .leading)
        .padding(.top, 50)
        .focusSection()
        .onChange(of: focusedItemID.wrappedValue) { _, newID in
            if let newID {
                let isUnder = (newID == items.first?.id)
                if isTitleLifted != isUnder {
                    isTitleLifted = isUnder
                }
            } else {
                Task {
                    try? await Task.sleep(nanoseconds: 50_000_000)
                    if focusedItemID.wrappedValue == nil && isTitleLifted {
                        isTitleLifted = false
                    }
                }
            }
        }
    }

    private var cellCount: Int {
        if isLoading && items.isEmpty {
            return 8
        }

        return items.count + (showsLoadingTail ? 1 : 0)
    }

    private var rowCount: Int {
        guard cellCount > 0 else { return 0 }
        return Int(ceil(Double(cellCount) / Double(columnCount)))
    }

    @ViewBuilder
    private func gridCell(at index: Int) -> some View {
        if isLoading && items.isEmpty {
            if index < cellCount {
                HomePosterSkeletonCard()
            }
        } else if items.indices.contains(index) {
            let item = items[index]
            HomePosterCard(item: item) {
                openAnimeDetail(item.id)
            }
            .id(item.id)
            .accessibilityIdentifier("home_trending_card_\(index)")
            .focused(focusedItemID, equals: item.id)
            .onMoveCommand { direction in
                if isTopmostSection && index < columnCount && direction == .up {
                    onMoveUpToHero()
                }
            }
            .onAppear {
                onItemAppear?(item)
            }
        } else if showsLoadingTail && index == items.count {
            HomePosterSkeletonCard()
        }
    }

    private func contentWidth(for width: CGFloat) -> CGFloat {
        max(0, width - horizontalPadding * 2)
    }

    private func columnSpacing(for width: CGFloat) -> CGFloat {
        let contentWidth = contentWidth(for: width)
        let posterTotalWidth = CGFloat(columnCount) * posterWidth
        let spacingSlotCount = max(columnCount - 1, 1)

        guard contentWidth > posterTotalWidth else {
            return minimumColumnSpacing
        }

        return max(
            minimumColumnSpacing,
            (contentWidth - posterTotalWidth) / CGFloat(spacingSlotCount)
        )
    }
}

#Preview {
    HomeView(openAnimeDetail: { _ in })
}
